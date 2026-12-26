# jacobi1d - 1D Jacobi 3-point stencil, x86-64 Linux, GNU as, AT&T syntax.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Uses AVX2 (no AVX-512). No function calls. Works for any n >= 3, tsteps >= 1.

    .text

# ---------------------------------------------------------------
# Macro STENCIL src, dst
#   For every interior element (indices 1 .. n-2):
#       dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
#   Elements 0 and n-1 of dst are left untouched.
#
#   Vector part:  floor((n-2)/4) vectors of 4 doubles, unaligned loads.
#   A vector covering interior indices i..i+3 needs:
#       src[i-1..i+2]  (base + 0)
#       src[i  ..i+3]  (base + 8)
#       src[i+1..i+4]  (base + 16)
#   Tail part:    remaining (n-2) & 3 elements done scalar.
#
# Clobbers: rax, r8, r9, r10, r11, ymm0-ymm2, xmm0.
# Preserves: rdi (tsteps), rsi (n), rdx, rcx values are passed in via args.
# ---------------------------------------------------------------
.macro STENCIL src, dst
    movq    %rsi, %rax
    subq    $2, %rax                # rax = m = n - 2 (number of interior elements)

    # ---- vectorized part: process (m & ~3) interior elements ----
    movq    %rax, %r10
    andq    $-4, %r10
    shlq    $3, %r10                # r10 = 8 * (m & ~3) = source bytes consumed

    lea     (\src), %r8             # r8 -> &src[4v]        (byte offset 32*v)
    lea     8(\dst), %r9            # r9 -> &dst[1 + 4v]    (byte offset 8 + 32*v)

    movq    %r10, %r11
    testq   %r11, %r11
    jz      2f
1:
    vmovupd (%r8), %ymm0            # src[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1           # src[i   .. i+3]
    vmovupd 16(%r8), %ymm2          # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # src[i-1] + src[i]
    vaddpd  %ymm2, %ymm0, %ymm0     # + src[i+1]
    vdivpd  .LC3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r9)            # dst[i .. i+3]
    addq    $32, %r8
    addq    $32, %r9
    subq    $32, %r11
    jnz     1b

2:  # ---- scalar tail: last (m & 3) interior elements ----
    movq    %rax, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      4f
3:
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vdivsd  .LC3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     3b
4:
.endm

    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # rdi = tsteps (>= 1), rsi = n (>= 3), rdx = A, rcx = B
.Lstep:
    STENCIL %rdx, %rcx              # B interior <- average of A neighbors
    STENCIL %rcx, %rdx              # A interior <- average of B neighbors
    decq    %rdi
    jne     .Lstep                  # repeat tsteps times
    ret
.Lendfn:
    .size   jacobi1d, .Lendfn - jacobi1d

    .section .rodata
    .align 32
.LC3:
    .double 3.0, 3.0, 3.0, 3.0
