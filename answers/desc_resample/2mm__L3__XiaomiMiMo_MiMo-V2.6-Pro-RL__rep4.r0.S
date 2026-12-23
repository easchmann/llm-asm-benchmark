/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 * D[i][l]   = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
 *
 * All matrices are row-major.  tmp is used purely as scratch space.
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
        subq    $56, %rsp                 /* 16 byte aligned scratch area */

        /* register + stack arguments ----------------------------------- */
        movq    112(%rsp), %r12           /* B */
        movq    120(%rsp), %r13           /* C */
        movq    128(%rsp), %r15           /* D */

        vmovsd  %xmm0, 0(%rsp)            /* alpha */
        vmovsd  %xmm1, 8(%rsp)            /* beta  */
        movq    %rdi, 16(%rsp)            /* ni */
        movq    %rsi, 24(%rsp)            /* nj */
        movq    %rdx, 32(%rsp)            /* nk */
        movq    %rcx, 40(%rsp)            /* nl */

        vbroadcastsd 0(%rsp), %ymm6       /* alpha in all 4 lanes */
        vbroadcastsd 8(%rsp), %ymm7       /* beta  in all 4 lanes */

        /* ---- zero tmp (ni*nj doubles) -------------------------------- */
        movq    %rdi, %rax
        imulq   %rsi, %rax                /* ni*nj */
        movq    %r8, %r14                 /* pointer into tmp */
        vpxor   %ymm0, %ymm0, %ymm0
.Lzero_v:
        cmpq    $4, %rax
        jb      .Lzero_tail
        vmovupd %ymm0, (%r14)
        addq    $32, %r14
        subq    $4, %rax
        jmp     .Lzero_v
.Lzero_tail:
        testq   %rax, %rax
        jz      .Ltmp_i
.Lzero_s:
        movq    $0, (%r14)
        addq    $8, %r14
        decq    %rax
        jnz     .Lzero_s

/* ---------------------------------------------------------------------- */
/* phase 1:  tmp[i][j] += (alpha*A[i][k]) * B[k][j]                       */
/* ---------------------------------------------------------------------- */
.Ltmp_i:
        movq    16(%rsp), %r10            /* ni  (outer counter) */
        movq    24(%rsp), %rsi            /* nj */
        movq    32(%rsp), %rdx            /* nk */
        movq    %r8, %rbp                 /* tmp row pointer */
        movq    %r9, %rbx                 /* A row pointer */
.Ltmp_i_top:
        testq   %r10, %r10
        jz      .Lscale_D
        decq    %r10
        movq    %rdx, %rcx                /* k counter = nk */
        movq    %r12, %r11                /* B row pointer (restart per row) */
.Ltmp_k:
        testq   %rcx, %rcx
        jz      .Ltmp_i_next
        decq    %rcx
        vbroadcastsd (%rbx), %ymm2        /* a = A[i][k] */
        vmulpd  %ymm6, %ymm2, %ymm2       /* a = alpha * A[i][k] */
        addq    $8, %rbx
        movq    %rbp, %rax                /* pointer into this tmp row */
        movq    %rsi, %rdi                /* j counter = nj */
.Ltmp_j:
        cmpq    $4, %rdi
        jb      .Ltmp_j_tail
        vmovupd (%rax), %ymm0
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %rdi
        jmp     .Ltmp_j
.Ltmp_j_tail:
        testq   %rdi, %rdi
        jz      .Ltmp_k
.Ltmp_j_s:
        vmovsd  (%rax), %xmm0
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rdi
        jnz     .Ltmp_j_s
        jmp     .Ltmp_k
.Ltmp_i_next:
        leaq    (%rbp,%rsi,8), %rbp       /* next tmp row */
        jmp     .Ltmp_i_top

/* ---------------------------------------------------------------------- */
/* D = beta * D                                                           */
/* ---------------------------------------------------------------------- */
.Lscale_D:
        movq    16(%rsp), %rax            /* ni */
        imulq   40(%rsp), %rax            /* ni*nl */
        movq    %r15, %r14
.Lscale_v:
        cmpq    $4, %rax
        jb      .Lscale_tail
        vmovupd (%r14), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%r14)
        addq    $32, %r14
        subq    $4, %rax
        jmp     .Lscale_v
.Lscale_tail:
        testq   %rax, %rax
        jz      .Lprod_i
.Lscale_s:
        vmovsd  (%r14), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14)
        addq    $8, %r14
        decq    %rax
        jnz     .Lscale_s

/* ---------------------------------------------------------------------- */
/* phase 2:  D[i][l] += tmp[i][j] * C[j][l]                               */
/* ---------------------------------------------------------------------- */
.Lprod_i:
        movq    16(%rsp), %r10            /* ni */
        movq    24(%rsp), %rsi            /* nj */
        movq    40(%rsp), %rdx            /* nl */
        movq    %r8, %rbp                 /* tmp row pointer */
.Lprod_i_top:
        testq   %r10, %r10
        jz      .Ldone
        decq    %r10
        movq    %r13, %r11                /* C row pointer (restart per row) */
        movq    %rbp, %r9                 /* pointer into this tmp row */
        movq    %rsi, %rcx                /* j counter = nj */
.Lprod_j:
        testq   %rcx, %rcx
        jz      .Lprod_i_next
        decq    %rcx
        vbroadcastsd (%r9), %ymm2         /* t = tmp[i][j] (already scaled) */
        addq    $8, %r9
        movq    %r15, %rax                /* pointer into this D row */
        movq    %rdx, %rdi                /* l counter = nl */
.Lprod_l:
        cmpq    $4, %rdi
        jb      .Lprod_l_tail
        vmovupd (%rax), %ymm0
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %rdi
        jmp     .Lprod_l
.Lprod_l_tail:
        testq   %rdi, %rdi
        jz      .Lprod_j
.Lprod_l_s:
        vmovsd  (%rax), %xmm0
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rdi
        jnz     .Lprod_l_s
        jmp     .Lprod_j
.Lprod_i_next:
        leaq    (%r15,%rdx,8), %r15       /* next D row */
        leaq    (%rbp,%rsi,8), %rbp       /* next tmp row */
        jmp     .Lprod_i_top

/* ---------------------------------------------------------------------- */
.Ldone:
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
