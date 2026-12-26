/*
 * mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *     D = alpha * A * B * C + beta * D
 *
 * Row-major matrices: A (ni x nk), B (nk x nj), C (nj x nl),
 * D (ni x nl, read and written), tmp (ni x nj scratch).
 *
 * System V AMD64 ABI at entry:
 *   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
 *   %xmm0 = alpha, %xmm1 = beta
 *   %r8 = tmp, %r9 = A
 *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *
 * Intermediate:  tmp = alpha * (A*B)      (rank-1 axpy over rows of B)
 * Final:         D  = tmp*C + beta*D      (rank-1 axpy over rows of C)
 *
 * No function calls, AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text

/* -----------------------------------------------------------------
 * Row kernels
 *
 *   zero_row  LEN : zero the LEN-element row pointed to by %r10
 *   scale_row LEN : multiply the LEN-element row at %r10 by the
 *                   broadcast value held in %ymm1
 *   axpy_row  LEN : add %ymm1 * (LEN-element row at %r11) into the
 *                   LEN-element row at %r10
 *
 * All kernels clobber %rcx, %ymm2/%xmm2, %ymm3/%xmm3 and advance the
 * row pointers (%r10, %r11) past the end of the row.
 * Widths: 4 doubles (ymm, 32 B), then 2 doubles (xmm, 16 B), then
 * 1 double (scalar, 8 B), so every length n >= 1 is covered exactly
 * with no over-read or over-write.
 * ----------------------------------------------------------------- */

        .macro  zero_row  len
        movq    \len, %rcx
        shrq    $2, %rcx
        je      1f
2:      vmovupd %ymm10, (%r10)
        addq    $32, %r10
        decq    %rcx
        jne     2b
1:      testq   $2, \len
        je      3f
        vmovupd %xmm10, (%r10)
        addq    $16, %r10
3:      testq   $1, \len
        je      4f
        vmovsd  %xmm10, (%r10)
4:
        .endm

        .macro  scale_row  len
        movq    \len, %rcx
        shrq    $2, %rcx
        je      1f
2:      vmovupd (%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r10)
        addq    $32, %r10
        decq    %rcx
        jne     2b
1:      testq   $2, \len
        je      3f
        vmovupd (%r10), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%r10)
        addq    $16, %r10
3:      testq   $1, \len
        je      4f
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
4:
        .endm

        .macro  axpy_row  len
        movq    \len, %rcx
        shrq    $2, %rcx
        je      1f
2:      vmovupd (%r11), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd (%r10), %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        decq    %rcx
        jne     2b
1:      testq   $2, \len
        je      3f
        vmovupd (%r11), %xmm2
        vmulpd  %xmm1, %xmm2, %xmm2
        vmovupd (%r10), %xmm3
        vaddpd  %xmm2, %xmm3, %xmm3
        vmovupd %xmm3, (%r10)
        addq    $16, %r10
        addq    $16, %r11
3:      testq   $1, \len
        je      4f
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r10), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)
4:
        .endm

/* ----------------------------------------------------------------- */

        .globl  mm2
        .type   mm2, @function
mm2:
        /* prologue: save the callee-saved registers we use */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* persistent parameters */
        movq    %rdi, %rbx              /* rbx  = ni */
        movq    %rsi, %r12              /* r12  = nj */
        movq    %rdx, %r13              /* r13  = nk */
        movq    %rcx, %r14              /* r14  = nl */
        movq    %r8,  %r15              /* r15  = tmp base */
        movq    %r9,  %rdi              /* rdi  = running A pointer */

        /* constants: zero vector, broadcast alpha and beta */
        vxorpd          %ymm10, %ymm10, %ymm10     /* 0.0 */
        vbroadcastsd    %xmm0, %ymm8               /* alpha in all lanes */
        vbroadcastsd    %xmm1, %ymm9               /* beta  in all lanes */

        /* ================= stage 1: tmp = alpha * (A*B) ================= */
        movq    48(%rsp), %r8           /* r8  = B base      (B rows) */
        movq    %r15, %rdx              /* rdx = tmp row i   (dst row) */
        movq    %rbx, %rax              /* rax = i counter   = ni */
.Lrow1:
        /* zero tmp[i, :] */
        movq    %rdx, %r10
        zero_row %r12

        /* for k = 0 .. nk-1: tmp[i,:] += A[i,k] * B[k,:] */
        movq    %r8, %rsi               /* rsi = B row k */
        movq    %r13, %r9               /* r9  = k counter = nk */
.Lk1:
        vbroadcastsd (%rdi), %ymm1      /* p = A[i,k] */
        addq    $8, %rdi                /* next A element (row stride = 8*nk) */
        movq    %rdx, %r10
        movq    %rsi, %r11
        axpy_row %r12
        leaq    (%rsi,%r12,8), %rsi     /* next B row */
        decq    %r9
        jne     .Lk1

        /* tmp[i,:] *= alpha */
        vmovapd %ymm8, %ymm1
        movq    %rdx, %r10
        scale_row %r12

        leaq    (%rdx,%r12,8), %rdx     /* next tmp row */
        decq    %rax
        jne     .Lrow1

        /* ================= stage 2: D = tmp*C + beta*D ================= */
        movq    56(%rsp), %r9           /* r9  = C base      (C rows) */
        movq    64(%rsp), %r8           /* r8  = D row i     (dst row) */
        movq    %r15, %rdi              /* rdi = running tmp element */
        movq    %rbx, %rax              /* rax = i counter   = ni */
.Lrow2:
        /* D[i,:] *= beta */
        vmovapd %ymm9, %ymm1
        movq    %r8, %r10
        scale_row %r14

        /* for j = 0 .. nj-1: D[i,:] += tmp[i,j] * C[j,:] */
        movq    %r9, %rsi               /* rsi = C row j */
        movq    %r12, %rdx              /* rdx = j counter = nj */
.Lj2:
        vbroadcastsd (%rdi), %ymm1      /* t = tmp[i,j] */
        addq    $8, %rdi                /* next tmp element (stride 8*nj per row) */
        movq    %r8, %r10
        movq    %rsi, %r11
        axpy_row %r14
        leaq    (%rsi,%r14,8), %rsi     /* next C row */
        decq    %rdx
        jne     .Lj2

        leaq    (%r8,%r14,8), %r8       /* next D row */
        decq    %rax
        jne     .Lrow2

        /* epilogue */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
