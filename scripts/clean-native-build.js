#!/usr/bin/env node

'use strict';

/*!
 * Remove node-gyp leftovers from bcrypto, bdb, goosig, and unbound.
 *
 * A .node file stays when its parent directory is not named obj.target.
 * Every other file in that module's build directory is removed, then
 * empty directories are removed. The compiled addon for each module
 * must still be present at build/Release/<name>.node.
 */

var fs = require('fs');
var path = require('path');
var basename = path.basename;
var dirname = path.dirname;
var extname = path.extname;
var join = path.join;

var MODULES = [
  'bcrypto',
  'bdb',
  'goosig',
  'unbound'
];

var KEPT = {
  bcrypto: 'bcrypto.node',
  bdb: 'leveldown.node',
  goosig: 'goosig.node',
  unbound: 'node_unbound.node'
};

function rimraf(target) {
  if (typeof target !== 'string')
    throw new TypeError('"path" must be a path.');

  var stat = null;

  try {
    stat = fs.lstatSync(target);
  } catch (e) {
    if (e.code === 'ENOENT' || e.code === 'EACCES')
      return;
    throw e;
  }

  if (stat.isDirectory()) {
    var list = null;

    try {
      list = fs.readdirSync(target);
    } catch (e) {
      if (e.code === 'ENOENT' || e.code === 'EACCES')
        return;
      throw e;
    }

    for (var i = 0; i < list.length; i++) {
      var name = list[i];
      rimraf(join(target, name));
    }

    try {
      fs.rmdirSync(target);
    } catch (e) {
      if (e.code === 'ENOENT' || e.code === 'EACCES' || e.code === 'ENOTEMPTY')
        return;
      throw e;
    }

    return;
  }

  if (extname(target) === '.node') {
    var dir = dirname(target);

    if (basename(dir) !== 'obj.target')
      return;
  }

  try {
    fs.unlinkSync(target);
  } catch (e) {
    if (e.code === 'ENOENT' || e.code === 'EACCES')
      return;
    throw e;
  }
}

function main() {
  var root = process.argv[2];

  if (!root) {
    console.error('usage: clean-native-build.js <node_modules>');
    process.exit(1);
  }

  for (var i = 0; i < MODULES.length; i++) {
    var name = MODULES[i];
    var dir = join(root, name, 'build');

    if (!fs.existsSync(dir)) {
      console.error('missing native build directory: ' + dir);
      process.exit(1);
    }

    rimraf(dir);

    var kept = join(dir, 'Release', KEPT[name]);

    if (!fs.existsSync(kept)) {
      console.error('missing compiled module: ' + kept);
      process.exit(1);
    }
  }
}

main();
