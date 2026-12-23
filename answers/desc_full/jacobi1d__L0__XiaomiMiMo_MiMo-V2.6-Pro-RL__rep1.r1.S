# ---------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B);
#
# System V AMD64 ABI:  tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
#
# for (t = 0; t < tsteps; t++) {
#     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;   i = 1 .. n-2
#     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;   i = 1 .. n-2
# }
#
# Elements 0 and n-1 of both arrays are boundary values and are never written.
# A and B do not overlap.  n >= 3, tsteps >= 1.
#
# Inner loops are vectorised with AVX (4 doubles per ymm register).  The sum
# is formed as (left + centre) + right and divided by 3.0 with a true
# division, exactly like the C code, so results are bit-for-bit identical.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# STENCIL src, dst
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0,  i = 1 .. n-2
#
#   \src, \dst : registers holding the array base addresses
#   %r12       : n-2 (number of elements to update), set up by the caller
#   clobbers   : %rax, %rcx, %r8, %r9, %ymm0/%ymm1/%ymm2, %xmm0
# ---------------------------------------------------------------------------
        .macro  STENCIL  src, dst

        movq    %r12, %rcx
        shrq    $2, %rcx                # vector iterations (4 outputs each)
        je      2f

        leaq    8(\src), %r8            # r8 -> src[1]
        leaq    8(\dst), %r9            # r9 -> dst[1]
1:
        vmovupd -8(%r8), %ymm0          # src[i-1 .. i+2]
        vmovupd  0(%r8), %ymm1          # src[i   .. i+3]
        vmovupd  8(%r8), %ymm2          # src[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm0     # left + centre
        vaddpd  %ymm2, %ymm0, %ymm0     # + right
        vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
        vmovupd %ymm0, 0(%r9)

        addq    $32, %r8
        addq    $32, %r9
        decq    %rcx
        jnz     1b

2:      # ---- scalar tail: the remaining (n-2) & 3 elements ----
        movq    %r12, %rax
        andl    $3, %eax                # number of leftover elements
        je      4f

        movq    %r12, %rcx
        andq    $-4, %rcx               # elements already handled
        leaq    8(\src, %rcx, 8), %r8   # -> src[1 + handled]
        leaq    8(\dst, %rcx, 8), %r9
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
        # Guards: nothing to do for n < 3 or tsteps <= 0.
        cmpq    $3, %rsi
        jl      .Lret
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    -2(%rsi), %r12          # r12 = n-2 (length of the updated part)
        movq    %rdx, %r13              # r13 = A
        movq    %rcx, %r14              # r14 = B
        movq    %rdi, %r15              # r15 = remaining time steps

        vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = [3.0 3.0 3.0 3.0]

.Lloop:
        STENCIL %r13, %r14              # B[i] from A
        STENCIL %r14, %r13              # A[i] from B

        decq    %r15
        jnz     .Lloop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0
