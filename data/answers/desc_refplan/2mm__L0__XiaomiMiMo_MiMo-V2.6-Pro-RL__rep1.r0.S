/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * System V AMD64:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A,
 *   xmm0=alpha, xmm1=beta,
 *   8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D   (at entry)
 *
 * tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]
 * D[i][l]   = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
 *
 * Row-major storage.  Arithmetic order follows the C source exactly:
 * (alpha*A[i][k]) is rounded once per k, then multiplied by B[k][j]
 * (rounded), then added to the accumulator; products are accumulated
 * in increasing order of the summation index.  Separate vmulpd/vaddpd
 * (no FMA) is used.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 6 pushes => 48 bytes; args B, C, D move to 56, 64, 72(%rsp) */
        movq    56(%rsp), %r10              /* B */
        movq    64(%rsp), %r11              /* C */
        movq    72(%rsp), %r12              /* D */

/* ------------------------------------------------------------------ */
/* Phase 1:  tmp = alpha * A * B                                       */
/*   r14 = pointer into row i of A (advances by 8 per k)               */
/*   r13 = pointer to row i of tmp (advances by 8*nj per i)            */
/*   r15 = pointer to row k of B (advances by 8*nj per k)              */
/*   rbx = i, rbp = k, rax = j                                         */
/*   r9  = nj & ~3                                                     */
/* ------------------------------------------------------------------ */
        movq    %r9, %r14                   /* row i of A */
        movq    %r8, %r13                   /* row i of tmp */
        movq    %rsi, %r9
        andq    $-4, %r9                    /* nj & ~3 */

        xorl    %ebx, %ebx                  /* i = 0 */
.Li1:
        cmpq    %rdi, %rbx
        jge     .Li1end

        /* tmp row must be zeroed (its contents are undefined) */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax
.Lzv:
        cmpq    %r9, %rax
        jge     .Lzt
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lzv
.Lzt:
        cmpq    %rsi, %rax
        jge     .Lzd
.Lzs:
        vmovsd  %xmm4, (%r13,%rax,8)
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lzs
.Lzd:

        movq    %r10, %r15                  /* row 0 of B */
        xorl    %ebp, %ebp                  /* k = 0 */
.Lk1:
        cmpq    %rdx, %rbp
        jge     .Lk1end

        vmulsd  (%r14), %xmm0, %xmm2        /* s = alpha * A[i][k] */
        vbroadcastsd %xmm2, %ymm2
        addq    $8, %r14                    /* next A element (=8*nk per row) */

        xorl    %eax, %eax                  /* j = 0 */
.Ljv1:
        cmpq    %r9, %rax
        jge     .Ljt1
        vmovupd (%r15,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm2, %ymm4         /* s * B[k][j] */
        vmovupd (%r13,%rax,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4         /* + tmp[i][j] */
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Ljv1
.Ljt1:
        cmpq    %rsi, %rax
        jge     .Ljd1
.Ljs1:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm5, %xmm2, %xmm4
        vmovsd  (%r13,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Ljs1
.Ljd1:
        addq    $1, %rbp                    /* k++ */
        leaq    (%r15,%rsi,8), %r15         /* next row of B */
        jmp     .Lk1
.Lk1end:
        leaq    (%r13,%rsi,8), %r13         /* next row of tmp */
        addq    $1, %rbx                    /* i++ ; r14 already advanced */
        jmp     .Li1
.Li1end:

/* ------------------------------------------------------------------ */
/* Phase 2:  D = beta * D + tmp * C                                    */
/*   r14 = row i of D (advances by 8*nl per i)                         */
/*   r13 = row i of tmp (advances by 8*nj per i)                       */
/*   r15 = row j of C (advances by 8*nl per j)                         */
/*   rbx = i, rbp = j, rax = l                                         */
/*   r9  = nl & ~3, ymm3 = broadcast beta                              */
/* ------------------------------------------------------------------ */
        vbroadcastsd %xmm1, %ymm3
        movq    %rcx, %r9
        andq    $-4, %r9                    /* nl & ~3 */

        movq    %r8, %r13                   /* row 0 of tmp */
        movq    %r12, %r14                  /* row 0 of D */
        xorl    %ebx, %ebx                  /* i = 0 */
.Li2:
        cmpq    %rdi, %rbx
        jge     .Li2end

        /* D[i][*] *= beta */
        xorl    %eax, %eax
.Ldv:
        cmpq    %r9, %rax
        jge     .Ldt
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Ldv
.Ldt:
        cmpq    %rcx, %rax
        jge     .Ldd
.Lds:
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jl      .Lds
.Ldd:

        movq    %r11, %r15                  /* row 0 of C */
        xorl    %ebp, %ebp                  /* j = 0 */
.Lj2:
        cmpq    %rsi, %rbp
        jge     .Lj2end

        vmovsd  (%r13,%rbp,8), %xmm2        /* t = tmp[i][j] */
        vbroadcastsd %xmm2, %ymm2

        xorl    %eax, %eax                  /* l = 0 */
.Llv:
        cmpq    %r9, %rax
        jge     .Llt
        vmovupd (%r15,%rax,8), %ymm5
        vmulpd  %ymm2, %ymm5, %ymm4         /* t * C[j][l] */
        vmovupd (%r14,%rax,8), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm4         /* + D[i][l] */
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Llv
.Llt:
        cmpq    %rcx, %rax
        jge     .Lld
.Lls:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm4
        vmovsd  (%r14,%rax,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jl      .Lls
.Lld:
        addq    $1, %rbp                    /* j++ */
        leaq    (%r15,%rcx,8), %r15         /* next row of C */
        jmp     .Lj2
.Lj2end:
        leaq    (%r13,%rsi,8), %r13
        leaq    (%r14,%rcx,8), %r14
        addq    $1, %rbx                    /* i++ */
        jmp     .Li2
.Li2end:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
