#!/bin/bash
#
mount | grep -v -E "docker|/run|/var|/dev|/sys"

