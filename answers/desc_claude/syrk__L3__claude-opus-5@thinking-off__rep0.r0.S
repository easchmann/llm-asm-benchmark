    .text
    .globl syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C
 *   rcx = A
 *
 *  for i in 0..n-1:
 *     for j in 0..i:
 *        C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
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

    /* broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm14       /* not strictly needed, keep scalar too */
    vmovapd %xmm0, %xmm12            /* alpha scalar */
    vmovapd %xmm1, %xmm13            /* beta scalar */

    /* r8  = i (row index) */
    xor     %r8, %r8
    /* r9  = i*n  (element offset of C row i) */
    xor     %r9, %r9
    /* r10 = i*m  (element offset of A row i) */
    xor     %r10, %r10

.Lrow_loop:
    /* pointers for row i */
    lea     (%rdx,%r9,8), %r11       /* &C[i*n] */
    lea     (%rcx,%r10,8), %r12      /* &A[i*m] */

    xor     %rbx, %rbx               /* j = 0 */
    xor     %r13, %r13               /* j*m */

.Lcol_loop:
    lea     (%rcx,%r13,8), %r14      /* &A[j*m] */

    /* ---- dot product of A[i,:] and A[j,:] over m elements ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %rsi, %r15               /* k counter */
    xor     %rax, %rax               /* k index */

    cmp     $16, %r15
    jb      .Ltail4_check

.Lk16:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd 64(%r12,%rax,8), %ymm6
    vmovupd 96(%r12,%rax,8), %ymm7
    vmovupd (%r14,%rax,8), %ymm8
    vmovupd 32(%r14,%rax,8), %ymm9
    vmovupd 64(%r14,%rax,8), %ymm10
    vmovupd 96(%r14,%rax,8), %ymm11
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rax
    sub     $16, %r15
    cmp     $16, %r15
    jae     .Lk16

.Ltail4_check:
    cmp     $4, %r15
    jb      .Lhoriz

.Lk4:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%r14,%rax,8), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    sub     $4, %r15
    cmp     $4, %r15
    jae     .Lk4

.Lhoriz:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0 = partial dot (scalar) */

    /* scalar remainder */
    test    %r15, %r15
    jz      .Lcombine

.Lk1:
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $1, %rax
    sub     $1, %r15
    jnz     .Lk1

.Lcombine:
    /* C[i*n+j] = beta*C[i*n+j] + alpha*dot */
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    add     $1, %rbx
    add     %rsi, %r13
    cmp     %r8, %rbx
    jbe     .Lcol_loop

    /* next row */
    add     $1, %r8
    add     %rdi, %r9
    add     %rsi, %r10
    cmp     %rdi, %r8
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
