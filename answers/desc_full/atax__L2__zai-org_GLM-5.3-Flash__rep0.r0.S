/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T (A * x) for an m x n row-major matrix A.
 * Step 1: tmp[i] = sum_j A[i*n+j] * x[j]   (i = 0..m-1)
 * Step 2: y[j]   = sum_i A[i*n+j] * tmp[i] (j = 0..n-1)
 *         implemented as a row-wise rank-1 update on y.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses SSE2/AVX (128/256-bit doubles), no AVX-512, no calls.
 *
 * Register usage (SysV): rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
 * Callee-saved copy:     rbx=m rbp=n r12=A r13=x r14=y r15=tmp
 */
    .text
    .p2align 4
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* m                                  */
    mov     %rsi, %rbp              /* n                                  */
    mov     %rdx, %r12              /* A (base pointer, kept intact)      */
    mov     %rcx, %r13              /* x                                  */
    mov     %r8,  %r14              /* y                                  */
    mov     %r9,  %r15              /* tmp                                */

/* ------------------------------------------------------------------ */
/* Step 1: tmp[i] = A[i,:] . x                                        */
/* ------------------------------------------------------------------ */
    xor     %eax, %eax              /* i = 0 */
.Li1:
    /* r10 = &A[i*n] */
    mov     %rax, %r10
    imul    %rbp, %r10
    lea     (%r12,%r10,8), %r10

    /* vectorized dot product, n rounded down to multiple of 8 */
    mov     %rbp, %rdx
    and     $-8, %rdx
    xor     %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 */
    vxorpd  %ymm6, %ymm6, %ymm6     /* acc1 */
    cmp     %rdx, %rcx
    jae     .Lmid1
.Lvec1:
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%r10,%rcx,8), %ymm3
    vmovupd 32(%r13,%rcx,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    add     $8, %rcx
    cmp     %rdx, %rcx
    jb      .Lvec1
.Lmid1:
    /* handle one leftover 4-element block if n % 8 == 4 (mod 8) */
    mov     %rbp, %r8
    and     $-4, %r8
    cmp     %r8, %rdx
    jae     .Ltail1
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %r8, %rcx
.Ltail1:
    /* scalar tail (0..3 elements) */
    vxorpd  %xmm3, %xmm3, %xmm3
    cmp     %rbp, %rcx
    jae     .Lhsum1
.Lsc1:
    vmovsd  (%r10,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rcx
    cmp     %rbp, %rcx
    jb      .Lsc1
.Lhsum1:
    vaddsd  %xmm3, %xmm0, %xmm0
    /* horizontal sum of ymm0 + ymm6 */
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $1, %ymm6, %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    /* tmp[i] = result */
    inc     %rax
    cmp     %rbx, %rax
    jb      .Li1

/* ------------------------------------------------------------------ */
/* Zero y (length n)                                                  */
/* ------------------------------------------------------------------ */
    mov     %rbp, %rdx
    and     $-4, %rdx
    xor     %ecx, %ecx
    vxorps  %ymm6, %ymm6, %ymm6
.Lzv:
    vmovups %ymm6, (%r14,%rcx,8)
    add     $4, %rcx
    cmp     %rdx, %rcx
    jb      .Lzv
    cmp     %rbp, %rdx
    jae     .Lzdone
.Lzt:
    vmovsd  %xmm6, (%r14,%rdx,8)
    inc     %rdx
    cmp     %rbp, %rdx
    jb      .Lzt
.Lzdone:

/* ------------------------------------------------------------------ */
/* Step 2: y[j] += A[i*n+j] * tmp[i] for each row i (rank-1 update)    */
/* ------------------------------------------------------------------ */
    xor     %eax, %eax              /* i = 0 */
.Li2:
    /* r10 = &A[i*n] */
    mov     %rax, %r10
    imul    %rbp, %r10
    lea     (%r12,%r10,8), %r10

    /* ymm4 = broadcast tmp[i] (AVX-only broadcast) */
    vmovsd  (%r15,%rax,8), %xmm4
    vmovddup %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

    mov     %rbp, %rdx
    and     $-8, %rdx
    xor     %ecx, %ecx
    cmp     %rdx, %rcx
    jae     .Lmid2
.Lvec2:
    vmovupd (%r10,%rcx,8), %ymm1    /* A row */
    vmulpd  %ymm4, %ymm1, %ymm2     /* A * tmp[i] */
    vmovupd (%r14,%rcx,8), %ymm0    /* y */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovups %ymm0, (%r14,%rcx,8)
    vmovupd 32(%r10,%rcx,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm2
    vmovupd 32(%r14,%rcx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovups %ymm3, 32(%r14,%rcx,8)
    add     $8, %rcx
    cmp     %rdx, %rcx
    jb      .Lvec2
.Lmid2:
    /* one leftover 4-element block */
    mov     %rbp, %r8
    and     $-4, %r8
    cmp     %r8, %rdx
    jae     .Ltail2
    vmovupd (%r10,%rcx,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm2
    vmovupd (%r14,%rcx,8), %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovups %ymm0, (%r14,%rcx,8)
    mov     %r8, %rcx
.Ltail2:
    /* scalar tail */
    cmp     %rbp, %rcx
    jae     .Lnext2
.Lsc2:
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1     /* xmm4 lane0 = tmp[i] */
    vmovsd  (%r14,%rcx,8), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rcx,8)
    inc     %rcx
    cmp     %rbp, %rcx
    jb      .Lsc2
.Lnext2:
    inc     %rax
    cmp     %rbx, %rax
    jb      .Li2

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, .-atax
