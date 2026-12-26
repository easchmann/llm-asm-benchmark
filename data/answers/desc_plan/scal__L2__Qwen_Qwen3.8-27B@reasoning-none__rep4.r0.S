# scal.s - x86-64 AT&T syntax, AVX enabled
# void scal(long n, double a, double *x)
# System V AMD64 ABI:
#   %edi = n
#   %edx = a (passed in xmm0 actually for double in System V)
#   %rcx = x (pointer)

# Wait - correction on calling convention:
# In System V AMD64, the first 6 arguments are:
#   integer/pointer: %rdi, %rsi, %rdx, %rcx, %r8, %r9
#   floating point: %xmm0, %xmm1, %xmm2, %xmm3, ...
#
# So for void scal(long n, double a, double *x):
#   %rdi = n
#   %xmm0 = a (double goes in xmm0)
#   %rsi = x (pointer, next integer arg register)
#
# Let me re-read: "edi: n", "edx: a", "rcx: x" - but that's wrong per System V.
# The plan had the argument mapping wrong. Let me fix it.

# Correct System V mapping for scal(long n, double a, double *x):
#   %rdi = n (long)
#   %xmm0 = a (double - floating point args use xmm registers)
#   %rsi = x (pointer - second integer argument)

    .text
    .globl scal
    .type scal, @function

scal:
    # %rdi = n
    # %xmm0 = a (scalar double)
    # %rsi = x (pointer to array)

    # Move arguments to working registers
    mov %rdi, %rdi        # n -> use rdi as loop counter
    mov %rsi, %rcx        # x -> rcx as base pointer

    # Broadcast a from xmm0 to ymm0
    # xmm0 contains [a, 0, 0, 0] or just a in low 64 bits
    # vmovddup duplicates the low 64 bits to fill the register
    vmovddup %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Check if n < 8
    cmp $8, %rdi
    jl  .Ltail

    # Vector loop: process 8 doubles at a time
.Lvector_loop:
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * ymm0
    vmovupd %ymm1, (%rcx)
    add $64, %rcx
    sub $8, %rdi
    cmp $8, %rdi
    jge .Lvector_loop

.Ltail:
    # Handle remaining 0 to 7 elements with scalar operations
    cmp $0, %rdi
    jle .Lend

.Lscalar_loop:
    movsd (%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = xmm1 * a
    movsd %xmm1, (%rcx)
    add $8, %rcx
    dec %rdi
    jg .Lscalar_loop

.Lend:
    ret

    .size scal, .-scal
