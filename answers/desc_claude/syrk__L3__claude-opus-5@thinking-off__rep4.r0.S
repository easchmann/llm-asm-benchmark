    .text
    .globl syrk
    .type syrk, @function

/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *   rdi  = n
 *   rsi  = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx  = C   (n x n, row-major, only lower triangle j<=i updated)
 *   rcx  = A   (n x m, row-major)
 *
 * for i in 0..n-1:
 *   for j in 0..i:
 *     C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k<m} A[i*m+k]*A[j*m+k]
 *
 * Uses AVX2 + FMA, 4 accumulators, 16 doubles per iteration in the hot loop.
 */

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vmovapd %xmm0, %xmm12               /* xmm12 = alpha */
    vmovapd %xmm1, %xmm13               /* xmm13 = beta  */

    mov     %rdi, %r8                   /* r8  = n */
    mov     %rsi, %r9                   /* r9  = m */
    mov     %rdx, %r10                  /* r10 = C base */
    mov     %rcx, %r11                  /* r11 = A base */

    lea     0(,%r9,8), %rcx             /* rcx = m*8 : A row stride in bytes */
    lea     0(,%r8,8), %rdx             /* rdx = n*8 : C row stride in bytes */

    xor     %r12, %r12                  /* i = 0 */
    mov     %r11, %r13                  /* r13 = &A[i*m] */
    mov     %r10, %r14                  /* r14 = &C[i*n] */

.Li_loop:
    xor     %rbx, %rbx                  /* j = 0 */
    mov     %r11, %r15                  /* r15 = &A[j*m] */

.Lj_loop:
    /* ---- dot = sum_k A[i*m+k] * A[j*m+k] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xor     %rax, %rax                  /* k = 0 */

    mov     %r9, %rdi
    and     $-16, %rdi                  /* m & ~15 */
    jz      .Lk4_pre

.Lk16_loop:
    vmovupd   (%r13,%rax,8), %ymm4
    vmovupd 32(%r13,%rax,8), %ymm5
    vmovupd 64(%r13,%rax,8), %ymm6
    vmovupd 96(%r13,%rax,8), %ymm7
    vmovupd   (%r15,%rax,8), %ymm8
    vmovupd 32(%r15,%rax,8), %ymm9
    vmovupd 64(%r15,%rax,8), %ymm10
    vmovupd 96(%r15,%rax,8), %ymm11
    vfmadd231pd %ymm4,  %ymm8,  %ymm0
    vfmadd231pd %ymm5,  %ymm9,  %ymm1
    vfmadd231pd %ymm6,  %ymm10, %ymm2
    vfmadd231pd %ymm7,  %ymm11, %ymm3
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Lk16_loop

.Lk4_pre:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    mov     %r9, %rdi
    and     $-4, %rdi                   /* m & ~3 */
    cmp     %rdi, %rax
    jae     .Lk_hsum

.Lk4_loop:
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm0
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lk4_loop

.Lk_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0 = partial dot (scalar) */

    cmp     %r9, %rax
    jae     .Lstore

.Lk_tail_loop:
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    inc     %rax
    cmp     %r9, %rax
    jb      .Lk_tail_loop

.Lstore:
    vmulsd  %xmm12, %xmm0, %xmm0        /* alpha*dot */
    vmovsd  (%r14,%rbx,8), %xmm1        /* C[i*n+j] */
    vfmadd132sd %xmm13, %xmm0, %xmm1    /* beta*C + alpha*dot */
    vmovsd  %xmm1, (%r14,%rbx,8)

    add     %rcx, %r15                  /* &A[(j+1)*m] */
    inc     %rbx
    cmp     %r12, %rbx
    jbe     .Lj_loop                    /* loop while j <= i */

    add     %rcx, %r13                  /* &A[(i+1)*m] */
    add     %rdx, %r14                  /* &C[(i+1)*n] */
    inc     %r12
    cmp     %r8, %r12
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size syrk, .-syrk
