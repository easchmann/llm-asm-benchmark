    .text
    .p2align 4
    .globl gemver
    .type  gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64 args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A,
 *   rdx=u1, rcx=v1, r8=u2, r9=v2,
 *   stack: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp)  (after pushes)
 *
 * Uses AVX/AVX2 (no AVX-512, no FMA, no calls).
 * Phase order and per-element operation order follow the C reference;
 * phases 1-3 are bit-exact, phase 4 accumulates the j-sum in lanes.
 */
gemver:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi,     %r15            /* n  */
    mov    %rsi,     %rbx            /* A  */
    mov    56(%rsp), %r12            /* x  */
    mov    48(%rsp), %r13            /* w  */
    mov    64(%rsp), %r14            /* y  */

    vbroadcastsd %xmm0, %ymm13        /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm12        /* beta  in all lanes */

/* ---------------- phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
    mov    %rbx, %rsi                /* current row base */
    mov    %r15, %rdi
    imul   %rdi, %rdi                /* n*n */
    lea    (%rbx, %rdi, 8), %rdi     /* one past end of A */
.Lp1_row:
    vbroadcastsd (%rdx), %ymm8        /* u1[i] */
    vbroadcastsd (%r8),  %ymm9        /* u2[i] */
    add    $8, %rdx
    add    $8, %r8
    xor    %eax, %eax                /* byte offset j within row */
    mov    %r15, %r11
    shr    $2, %r11                  /* count of 4-column blocks */
    jz     .Lp1_tset
.Lp1_blk:
    vmovupd (%rcx, %rax), %ymm0       /* v1[j..j+3] */
    vmulpd  %ymm8, %ymm0, %ymm0       /* u1[i]*v1[j..] */
    vmovupd (%r9, %rax), %ymm1        /* v2[j..j+3] */
    vmulpd  %ymm9, %ymm1, %ymm1       /* u2[i]*v2[j..] */
    vmovupd (%rsi, %rax), %ymm2       /* A[i][j..j+3] */
    vaddpd  %ymm0, %ymm2, %ymm2       /* A + t1 */
    vaddpd  %ymm1, %ymm2, %ymm2       /* + t2 */
    vmovupd %ymm2, (%rsi, %rax)
    add    $32, %rax
    dec    %r11
    jnz    .Lp1_blk
.Lp1_tset:
    mov    %r15, %r11
    and    $3, %r11
    jz     .Lp1_rowdone
.Lp1_tail:
    vmulsd (%rcx, %rax), %xmm8, %xmm2
    vmulsd (%r9, %rax),  %xmm9, %xmm3
    vmovsd (%rsi, %rax), %xmm4
    vaddsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi, %rax)
    add    $8, %rax
    dec    %r11
    jnz    .Lp1_tail
.Lp1_rowdone:
    lea    (%rsi, %r15, 8), %rsi     /* advance to next row */
    cmp    %rdi, %rsi
    jb     .Lp1_row

/* ---------------- phase 2: x[i] += beta * A[j][i] * y[j] ----------
   i/j loops are swapped so A is streamed row-wise; every x[i] still
   receives its terms in exactly the original j order. */
    mov    %r15, %r9
    shr    $3, %r9                   /* full 8-lane blocks */
    mov    %r15, %r8
    and    $4, %r8                   /* extra 4-lane block flag */
    mov    %r15, %rdx
    and    $3, %rdx                  /* 1..3 element remainder */
    mov    %rbx, %rsi                /* current A row (row j) */
    mov    %r14, %r10                /* &y[j] */
    mov    %r15, %rcx                /* j = n */
.Lp2_j:
    vbroadcastsd (%r10), %ymm11       /* y[j] */
    add    $8, %r10
    xor    %eax, %eax                /* byte offset i */
    mov    %r9, %r11
    test   %r11, %r11
    jz     .Lp2_b4
.Lp2_8:
    vmovupd (%rsi, %rax), %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0      /* beta * A */
    vmulpd  %ymm11, %ymm0, %ymm0      /*  * y[j] */
    vmovupd (%r12, %rax), %ymm1       /* x[i..i+3] */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%rsi, %rax), %ymm2
    vmulpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm11, %ymm2, %ymm2
    vmovupd 32(%r12, %rax), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm1, (%r12, %rax)
    vmovupd %ymm3, 32(%r12, %rax)
    add    $64, %rax
    dec    %r11
    jnz    .Lp2_8
.Lp2_b4:
    test   %r8, %r8
    jz     .Lp2_tchk
    vmovupd (%rsi, %rax), %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vmovupd (%r12, %rax), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r12, %rax)
    add    $32, %rax
.Lp2_tchk:
    test   %rdx, %rdx
    jz     .Lp2_jnext
    mov    %rdx, %r11
.Lp2_s:
    vmulsd (%rsi, %rax), %xmm12, %xmm0
    vmulsd %xmm11,        %xmm0,  %xmm0
    vmovsd (%r12, %rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %rax)
    add    $8, %rax
    dec    %r11
    jnz    .Lp2_s
.Lp2_jnext:
    lea    (%rsi, %r15, 8), %rsi     /* next row of A */
    dec    %rcx
    jnz    .Lp2_j

/* ---------------- phase 3: x[i] += z[i] --------------------------- */
    mov    %r12, %rdi                /* x */
    mov    72(%rsp), %rsi            /* z */
    mov    %r15, %r11
    shr    $2, %r11
    jz     .Lp3_tset
.Lp3_blk:
    vmovupd (%rdi), %ymm0
    vaddpd  (%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    add    $32, %rsi
    dec    %r11
    jnz    .Lp3_blk
.Lp3_tset:
    mov    %r15, %r11
    and    $3, %r11
    jz     .Lp3_done
.Lp3_s:
    vmovsd (%rdi), %xmm1
    vaddsd (%rsi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %r11
    jnz    .Lp3_s
.Lp3_done:

/* ---------------- phase 4: w[i] += alpha * sum_j A[i][j] * x[j] ----
   vectorised over j with two 4-lane accumulators, horizontal sum at
   the end, leftover terms handled sequentially. */
    mov    %r15, %r9
    shr    $3, %r9
    mov    %r15, %r8
    and    $4, %r8
    mov    %r15, %rdx
    and    $3, %rdx
    mov    %rbx, %rdi                /* current A row (row i) */
    mov    %r15, %rcx                /* i = n */
.Lp4_row:
    vxorpd %ymm4, %ymm4, %ymm4       /* accumulator block 1 */
    vxorpd %ymm5, %ymm5, %ymm5       /* accumulator block 2 */
    xor    %eax, %eax                /* byte offset j */
    mov    %r9, %r11
    test   %r11, %r11
    jz     .Lp4_comb
.Lp4_8:
    vmovupd (%rdi, %rax), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0     /* alpha * A */
    vmovupd (%r12, %rax), %ymm1      /* x[j..j+3] */
    vmulpd  %ymm1, %ymm0, %ymm0      /*  * x[j..] */
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%rdi, %rax), %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vmovupd 32(%r12, %rax), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    add    $64, %rax
    dec    %r11
    jnz    .Lp4_8
.Lp4_comb:
    vaddpd %ymm5, %ymm4, %ymm4
    test   %r8, %r8
    jz     .Lp4_hsum
    vmovupd (%rdi, %rax), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd (%r12, %rax), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add    $32, %rax
.Lp4_hsum:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd    %xmm0, %xmm4, %xmm4    /* {s0+s2, s1+s3} */
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd    %xmm1, %xmm4, %xmm0    /* total of vector part */
    test   %rdx, %rdx
    jz     .Lp4_wst
    mov    %rdx, %r11
.Lp4_s:
    vmulsd (%rdi, %rax), %xmm13, %xmm2
    vmulsd (%r12, %rax), %xmm2,  %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add    $8, %rax
    dec    %r11
    jnz    .Lp4_s
.Lp4_wst:
    vaddsd (%r13), %xmm0, %xmm0      /* + w[i] */
    vmovsd %xmm0, (%r13)
    add    $8, %r13
    lea    (%rdi, %r15, 8), %rdi     /* next row */
    dec    %rcx
    jnz    .Lp4_row

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
