#!/bin/bash

sudo systemctl restart nmbd
sudo systemctl restart smbd

sudo mount -a

