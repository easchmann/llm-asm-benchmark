# void prefix_sum(long n, const long *a, long *out)
#
# Computes the inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].
#
# Strategy: process 4 elements (one ymm register) per iteration using AVX2.
# Within each block an inclusive scan is done with two Hillis-Steele steps
# (shift by one lane, then shift by two lanes). A running carry (the sum of
# all previous blocks) is kept as a broadcast 64-bit value in ymm4 and added
# to each scanned block. Remaining 0..3 elements are handled with a scalar
# loop.
#
# System V AMD64: n = rdi, a = rsi, out = rdx.
# Only caller-saved registers are used.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    mov     %rsi, %r8               # r8 = a
    mov     %rdx, %r9               # r9 = out
    vpxor   %ymm4, %ymm4, %ymm4     # ymm4 = broadcast carry, starts at 0

    mov     %rdi, %r10              # number of full 4-element blocks
    shr     $2, %r10
    test    %r10, %r10
    jz      .Ltail

.Lblock_loop:
    vmovdqu (%r8), %ymm0           # v = a[i..i+3]

    # --- Hillis-Steele step 1: shift by one lane ---
    # t1 = (v0, v0, v1, v2), then zero lane 0
    vpermq  $0x90, %ymm0, %ymm1    # (v0,v0,v1,v2)
    vpxor   %ymm2, %ymm2, %ymm2    # zero
    vpblendd $0x03, %ymm2, %ymm1, %ymm1   # (0,v0,v1,v2)
    vpaddq  %ymm1, %ymm0, %ymm0    # p1 = (v0, v0+v1, v1+v2, v2+v3)

    # --- Hillis-Steele step 2: shift by two lanes ---
    vpermq  $0x44, %ymm0, %ymm1    # (p1_0, p1_1, p1_0, p1_1)
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1   # (0,0,p1_0,p1_1)
    vpaddq  %ymm1, %ymm0, %ymm0    # fully scanned block (exclusive of carry)

    # --- add running carry and update it ---
    vpermq  $0xFF, %ymm0, %ymm1    # broadcast last scanned element
    vpaddq  %ymm4, %ymm1, %ymm1    # new carry = old carry + (v0+v1+v2+v3)
    vpaddq  %ymm4, %ymm0, %ymm0    # block result including carry
    vmovdqu %ymm0, (%r9)
    vmovdqa %ymm1, %ymm4           # save new carry

    add     $32, %r8
    add     $32, %r9
    dec     %r10
    jnz     .Lblock_loop

.Ltail:
    mov     %rdi, %rcx              # remaining element count
    and     $3, %rcx
    jz      .Ldone
    vmovq   %xmm4, %rax             # scalar carry from vector carry

.Ltail_loop:
    add     (%r8), %rax             # carry += a[i]
    mov     %rax, (%r9)             # out[i] = carry
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, . - prefix_sum
