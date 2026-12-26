# jacobi1d - tsteps iterations of a 3-point Jacobi stencil over the interior
# points 1..n-2 of A and B.  Each iteration performs:
#     pass 1:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#     pass 2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
# Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#     rdi = tsteps, rsi = n, rdx = A, rcx = B     (System V AMD64)
#
# Main body is vectorized with AVX (4 doubles per ymm); the remainder
# (fewer than 4 elements) is handled with VEX-encoded scalar double ops.
# No calls, no AVX-512.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .p2align 4
jacobi1d:
    vmovupd .Lthree(%rip), %ymm15          # ymm15 = {3.0, 3.0, 3.0, 3.0}
                                           # (low lane serves vdivsd)
    lea     -2(%rsi), %r8                  # r8 = m = n - 2 = interior count

.Ltime_step:
    /* ------------- pass 1: B interior = stencil of A ------------- */
    xor     %r10d, %r10d                   # j = 0   (B[j+1] = f(A[j..j+2]))
    lea     -4(%r8), %r9                   # last j with a full 4-wide block
.Lp1_vec:
    cmp     %r9, %r10                      # j <= m-4 ?
    jg      .Lp1_tail
    vmovupd (%rdx,%r10,8), %ymm0           # A[j .. j+3]
    vmovupd 8(%rdx,%r10,8), %ymm1          # A[j+1 .. j+4]
    vmovupd 16(%rdx,%r10,8), %ymm2         # A[j+2 .. j+5]
    vaddpd  %ymm1, %ymm0, %ymm0            # A[j+k] + A[j+k+1]
    vaddpd  %ymm2, %ymm0, %ymm0            # ... + A[j+k+2]
    vdivpd  %ymm15, %ymm0, %ymm0           # ... / 3
    vmovupd %ymm0, 8(%rcx,%r10,8)          # B[j+1 .. j+4]
    add     $4, %r10
    jmp     .Lp1_vec
.Lp1_tail:                                 # 0..3 elements left
    lea     -1(%r8), %r9                   # last j = m - 1
.Lp1_scalar:
    cmp     %r9, %r10
    jg      .Lp1_done
    vmovsd  (%rdx,%r10,8), %xmm0           # A[j]
    vaddsd  8(%rdx,%r10,8), %xmm0, %xmm0   # + A[j+1]
    vaddsd  16(%rdx,%r10,8), %xmm0, %xmm0  # + A[j+2]
    vdivsd  %xmm15, %xmm0, %xmm0           # / 3
    vmovsd  %xmm0, 8(%rcx,%r10,8)          # B[j+1]
    inc     %r10
    jmp     .Lp1_scalar
.Lp1_done:

    /* ------------- pass 2: A interior = stencil of B ------------- */
    xor     %r10d, %r10d
    lea     -4(%r8), %r9
.Lp2_vec:
    cmp     %r9, %r10
    jg      .Lp2_tail
    vmovupd (%rcx,%r10,8), %ymm0           # B[j .. j+3]
    vmovupd 8(%rcx,%r10,8), %ymm1          # B[j+1 .. j+4]
    vmovupd 16(%rcx,%r10,8), %ymm2         # B[j+2 .. j+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r10,8)          # A[j+1 .. j+4]
    add     $4, %r10
    jmp     .Lp2_vec
.Lp2_tail:
    lea     -1(%r8), %r9
.Lp2_scalar:
    cmp     %r9, %r10
    jg      .Lp2_done
    vmovsd  (%rcx,%r10,8), %xmm0
    vaddsd  8(%rcx,%r10,8), %xmm0, %xmm0
    vaddsd  16(%rcx,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r10,8)          # A[j+1]
    inc     %r10
    jmp     .Lp2_scalar
.Lp2_done:

    dec     %rdi
    jnz     .Ltime_step

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  32
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
