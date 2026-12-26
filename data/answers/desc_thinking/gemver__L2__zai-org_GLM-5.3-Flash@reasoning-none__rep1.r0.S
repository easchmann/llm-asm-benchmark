/*
 * gemver -- PolyBench-style GEMVER kernel.
 *
 *   void gemver(long n, double alpha, double beta,
 *               double *A, const double *u1, const double *v1,
 *               const double *u2, const double *v2,
 *               double *w, double *x, const double *y, const double *z)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.  Uses only AVX
 * (256-bit, unaligned-capable) instructions --no AVX-512, no FMA.
 *
 * On entry (System V AMD64):
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1   A -> %rsi
 *   u1 -> %rdx  v1 -> %rcx  u2 -> %r8  v2 -> %r9
 *   w,x,y,z are the 7th..10th arguments, passed on the stack.
 *
 * Performed in order (each pass uses the results of the previous ones):
 *   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   2) x[i]    += beta*A[j][i]*y[j]      (j in ascending order, row-wise)
 *      x[i]    += z[i]
 *   3) w[i]    += alpha*A[i][j]*x[j]    (j in ascending order)
 * The per-element operation order matches the scalar reference, so the
 * floating-point results are bit-identical to naive C code.
 */

    .text
    .p2align 4
    .globl  gemver
    .type   gemver, @function

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* stack-passed arguments: at entry [rsp+8k]; rsp is now 48 lower */
    mov     56(%rsp), %r12          /* w */
    mov     64(%rsp), %r13          /* x */
    mov     72(%rsp), %r14          /* y */
    mov     80(%rsp), %r15          /* z */

    mov     %rdi, %rbx              /* rbx = n */
    shl     $3, %rdi                /* rdi = n*8 : row length in bytes */
    mov     %rbx, %rbp
    and     $-4, %rbp
    shl     $3, %rbp                /* rbp = (n & ~3)*8 : span of full 4-double vectors */

/* ---------- pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---------- */
    xor     %eax, %eax              /* i = 0 */
.L1row:
    vbroadcastsd (%rdx,%rax,8), %ymm3   /* all lanes = u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm4    /* all lanes = u2[i] */
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[i][0] */
    xor     %r11d, %r11d                /* r11 = byte offset within row */
    cmp     %rbp, %r11
    jae     .L1tail
.L1vec:
    vmulpd  (%rcx,%r11), %ymm3, %ymm2   /* u1[i]*v1[j..j+3] */
    vmulpd  (%r9,%r11), %ymm4, %ymm5    /* u2[i]*v2[j..j+3] */
    vaddpd  (%r10,%r11), %ymm2, %ymm2   /* + A[i][j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L1vec
.L1tail:
    cmp     %rdi, %r11
    jae     .L1done
    vmulsd  (%rcx,%r11), %xmm3, %xmm6   /* u1[i]*v1[j] */
    vmulsd  (%r9,%r11), %xmm4, %xmm7    /* u2[i]*v2[j] */
    vaddsd  (%r10,%r11), %xmm6, %xmm6   /* + A[i][j] */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10,%r11)
    add     $8, %r11
    jmp     .L1tail
.L1done:
    inc     %rax
    cmp     %rbx, %rax
    jb      .L1row

/* ---------- pass 2a: x[i] += beta*A[j][i]*y[j] (rows of A) ---------- */
    vpermilpd   $0, %xmm1, %xmm1        /* xmm1 = {beta, beta} */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = beta in all lanes */
    xor     %eax, %eax                  /* j = 0 */
.L2row:
    vbroadcastsd (%r14,%rax,8), %ymm2   /* all lanes = y[j] */
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[j][0] */
    xor     %r11d, %r11d
    cmp     %rbp, %r11
    jae     .L2tail
.L2vec:
    vmovupd (%r13,%r11), %ymm3          /* x[i..i+3] */
    vmulpd  (%r10,%r11), %ymm1, %ymm4   /* beta*A[j][i..i+3] */
    vmulpd  %ymm2, %ymm4, %ymm4         /* ... * y[j] */
    vaddpd  %ymm4, %ymm3, %ymm3         /* x + term */
    vmovupd %ymm3, (%r13,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L2vec
.L2tail:
    cmp     %rdi, %r11
    jae     .L2rowend
    vmulsd  (%r10,%r11), %xmm1, %xmm4       /* beta*A[j][i] */
    vmulsd  (%r14,%rax,8), %xmm4, %xmm4     /* ... * y[j] */
    vaddsd  (%r13,%r11), %xmm4, %xmm4       /* x[i] + term */
    vmovsd  %xmm4, (%r13,%r11)
    add     $8, %r11
    jmp     .L2tail
.L2rowend:
    inc     %rax
    cmp     %rbx, %rax
    jb      .L2row

/* ---------- pass 2b: x[i] += z[i] ---------- */
    xor     %r11d, %r11d
    cmp     %rbp, %r11
    jae     .L2ztail
.L2zvec:
    vmovupd (%r13,%r11), %ymm2
    vaddpd  (%r15,%r11), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L2zvec
.L2ztail:
    cmp     %rdi, %r11
    jae     .L2zdone
    vmovsd  (%r13,%r11), %xmm2
    vaddsd  (%r15,%r11), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r11)
    add     $8, %r11
    jmp     .L2ztail
.L2zdone:

/* ---------- pass 3: w[i] += alpha*A[i][j]*x[j] ---------- */
    vpermilpd   $0, %xmm0, %xmm0        /* xmm0 = {alpha, alpha} */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0 /* ymm0 = alpha in all lanes */
    xor     %eax, %eax                  /* i = 0 */
.L3row:
    mov     %rax, %r10
    imul    %rdi, %r10
    lea     (%rsi,%r10), %r10           /* r10 = &A[i][0] */
    xor     %r11d, %r11d
    cmp     %rbp, %r11
    jae     .L3tail
.L3vec:
    vmovupd (%r12,%r11), %ymm2          /* w[i..i+3] */
    vmulpd  (%r10,%r11), %ymm0, %ymm3   /* alpha*A[i][j..j+3] */
    vmulpd  (%r13,%r11), %ymm3, %ymm3   /* ... * x[j..j+3] */
    vaddpd  %ymm3, %ymm2, %ymm2         /* w + term */
    vmovupd %ymm2, (%r12,%r11)
    add     $32, %r11
    cmp     %rbp, %r11
    jb      .L3vec
.L3tail:
    cmp     %rdi, %r11
    jae     .L3done
    vmulsd  (%r10,%r11), %xmm0, %xmm4       /* alpha*A[i][j] */
    vmulsd  (%r13,%r11), %xmm4, %xmm4       /* ... * x[j] */
    vaddsd  (%r12,%r11), %xmm4, %xmm4       /* w[i] + term */
    vmovsd  %xmm4, (%r12,%r11)
    add     $8, %r11
    jmp     .L3tail
.L3done:
    inc     %rax
    cmp     %rbx, %rax
    jb      .L3row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
