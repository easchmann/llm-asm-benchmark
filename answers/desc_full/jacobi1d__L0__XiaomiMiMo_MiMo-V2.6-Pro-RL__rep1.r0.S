# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64:  tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
#
# Performed tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0,  1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0,  1 <= i <= n-2
#
# Indices 0 and n-1 of both arrays are boundary values and are never written.
# A and B do not overlap.  n >= 3, tsteps >= 1.
#
# Inner loops use AVX (256-bit, 4 doubles/lane).  The summation order
# ((left + centre) + right) and the exact division by 3.0 match the C code
# bit for bit; the SIMD body therefore produces identical results.

# ---------------------------------------------------------------------------
# STENCIL src, dst : dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0, i in [1,n-2]
#   src / dst are registers holding the base addresses.
#   %r12 holds n-2 (the number of updated elements).
# ---------------------------------------------------------------------------
        .macro  STENCIL src, dst

        movq    %r12, %rcx
        shrq    $2, %rcx                # vector iterations (4 outputs each)
        je      2f

        leaq    8(\src), %r8            # r8 -> src[i]   (starts at i = 1)
        leaq    8(\dst), %r9            # r9 -> dst[i]

1:
        vmovupd -8(%r8), %ymm0          # src[i-1 .. i+2]
        vmovupd  0(%r8), %ymm1          # src[i   .. i+3]
        vmovupd  8(%r8), %ymm2          # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # (left + centre)
        vaddpd  %ymm2, %ymm0, %ymm0     # + right
        vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
        vmovupd %ymm0, 0(%r9)

        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     1b

2:      # ---- scalar tail: the remaining (n-2) % 4 elements ----
        movq    %r12, %rax
        andl    $3, %eax                # number of leftover elements
        je      4f

        movq    %r12, %rcx
        andq    $-4, %rcx               # elements already done
        leaq    8(\src,\rcx,8), %r8     # -> src[1 + round-down]
        leaq    8(\dst,\rcx,8), %r9

3:
        vmovsd  -8(%r8), %xmm0
        vaddsd  0(%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%r9)

        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     3b

4:
        .endm
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # Guard: nothing to do for n < 3 or tsteps <= 0.
        cmpq    $3, %rsi
        jl      5f
        testq   %rdi, %rdi
        jle     5f

        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    -2(%rsi), %r12          # r12 = n-2 (constant)
        movq    %rdx, %r13              # r13 = A
        movq    %rcx, %r14              # r14 = B
        movq    %rdi, %r15              # r15 = loop counter

        vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = [3.0 3.0 3.0 3.0]

6:
        STENCIL %r13, %r14              # B from A
        STENCIL %r14, %r13              # A from B

        decq    %r15
        jnz     6b

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
5:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0
