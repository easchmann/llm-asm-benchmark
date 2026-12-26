#include <linux/unistd.h>

.text
.global scal
.type scal, @function

scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    # Allocate 8 bytes on stack to spill scalar 'a' for broadcasting
    sub     $8, %rsp
    movq    %xmm0, (%rsp)          # store a to memory
    vbroadcastsd (%rsp), %ymm0     # broadcast a to all 4 lanes of YMM0

    # Vector loop: process 4 doubles per iteration while n >= 4
    cmp     $4, %rdi
    jl      .Lsca                  # if n < 4, skip vector loop

.Lvec:
    vmovupd (%rsi), %ymm1          # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = ymm1 * ymm0 (broadcasted a)
    vmovupd %ymm1, (%rsi)          # store 4 doubles (unaligned)
    add     $32, %rsi              # advance pointer by 4*8 = 32 bytes
    sub     $4, %rdi               # decrement counter by 4
    cmp     $4, %rdi
    jge     .Lvec                  # continue while n >= 4

# Scalar loop: process remaining 0-3 elements
.Lsca:
    test    %rdi, %rdi
    jz      .Lend                  # if n == 0, done
    vmovsd  (%rsi), %xmm1          # load one double
    vmulsd  %xmm0, %xmm1, %xmm1    # multiply by a (still in xmm0)
    vmovsd  %xmm1, (%rsi)          # store result
    add     $8, %rsi               # advance pointer by 8 bytes
    dec     %rdi                   # decrement counter by 1
    jmp     .Lsca

.Lend:
    add     $8, %rsp               # restore stack
    ret

.size scal, .-scal
