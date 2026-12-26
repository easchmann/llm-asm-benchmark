    .text
    .globl  syrk
    .type   syrk, @function

/* void syrk(long n, long m, double alpha, double beta,
             double *C, const double *A)

   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

   for i in [0,n):
     for j in [0,i]:
       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
*/

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp
    mov     %rsp, %rbp                  /* rbp = scratch area base */

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vmovsd  %xmm0, %xmm0, %xmm12        /* xmm12 = alpha */
    vmovsd  %xmm1, %xmm1, %xmm13        /* xmm13 = beta  */

    mov     %rsi, %r8                   /* r8  = m               */
    lea     0(,%rdi,8), %r9             /* r9  = n*8  (C stride) */
    lea     0(,%rsi,8), %r10            /* r10 = m*8  (A stride) */
    mov     %rdi, 0(%rbp)               /* save n                */
    mov     %rcx, 8(%rbp)               /* save A base           */

    mov     %r8, %rsi
    and     $-8, %rsi
    mov     %rsi, 16(%rbp)              /* m8 = m & ~7           */
    mov     %r8, %rsi
    and     $-4, %rsi
    mov     %rsi, 24(%rbp)              /* m4 = m & ~3           */

    xor     %r11, %r11                  /* i = 0        */
    mov     %rcx, %r12                  /* r12 = &A[i]  */
    mov     %rdx, %r13                  /* r13 = &C[i]  */

/* ------------------------------------------------------------------ */
.Li_loop:
    mov     8(%rbp), %r14               /* r14 = &A[0] (j = 0) */
    xor     %rbx, %rbx                  /* j = 0               */
    lea     1(%r11), %r15               /* r15 = i+1 columns   */

/* ---------------- two j-rows per iteration ------------------------ */
.Lj_loop2:
    mov     %r15, %rax
    sub     %rbx, %rax
    cmp     $2, %rax
    jl      .Lj_tail

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xor     %rax, %rax                  /* k = 0        */
    mov     %r14, %rcx                  /* &A[j]        */
    lea     (%r14,%r10), %rdx           /* &A[j+1]      */
    mov     16(%rbp), %rsi              /* m8           */
    test    %rsi, %rsi
    je      .Lk2_4

.Lk2_8:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmovupd 32(%rcx,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm8
    vmovupd 32(%rdx,%rax,8), %ymm9
    vmulpd  %ymm4, %ymm8, %ymm8
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    add     $8, %rax
    cmp     %rsi, %rax
    jl      .Lk2_8

.Lk2_4:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2

    mov     24(%rbp), %rsi              /* m4 */
    cmp     %rsi, %rax
    jge     .Lk2_red
.Lk2_4L:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm6
    vmovupd (%rdx,%rax,8), %ymm8
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm2, %ymm2
    add     $4, %rax
    cmp     %rsi, %rax
    jl      .Lk2_4L

.Lk2_red:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0         /* dot(i,j)   */

    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2         /* dot(i,j+1) */

    cmp     %r8, %rax
    jge     .Lk2_store
.Lk2_1L:
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm6
    vmovsd  (%rdx,%rax,8), %xmm8
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm2, %xmm2
    add     $1, %rax
    cmp     %r8, %rax
    jl      .Lk2_1L

.Lk2_store:
    vmulsd  %xmm12, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm2, %xmm2
    vmovsd  (%r13,%rbx,8), %xmm4
    vmovsd  8(%r13,%rbx,8), %xmm5
    vmulsd  %xmm13, %xmm4, %xmm4
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm0, (%r13,%rbx,8)
    vmovsd  %xmm2, 8(%r13,%rbx,8)

    add     $2, %rbx
    lea     (%r14,%r10,2), %r14
    jmp     .Lj_loop2

/* ---------------- odd remaining j-row ----------------------------- */
.Lj_tail:
    cmp     %r15, %rbx
    jge     .Lj_done

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xor     %rax, %rax
    mov     %r14, %rcx                  /* &A[j] */

    mov     16(%rbp), %rsi              /* m8 */
    test    %rsi, %rsi
    je      .Lk1_4

.Lk1_8:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmovupd 32(%rcx,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    add     $8, %rax
    cmp     %rsi, %rax
    jl      .Lk1_8

.Lk1_4:
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     24(%rbp), %rsi              /* m4 */
    cmp     %rsi, %rax
    jge     .Lk1_red
.Lk1_4L:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rsi, %rax
    jl      .Lk1_4L

.Lk1_red:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    cmp     %r8, %rax
    jge     .Lk1_store
.Lk1_1L:
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $1, %rax
    cmp     %r8, %rax
    jl      .Lk1_1L

.Lk1_store:
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  (%r13,%rbx,8), %xmm4
    vmulsd  %xmm13, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)

/* ---------------- next i ------------------------------------------ */
.Lj_done:
    add     $1, %r11
    add     %r10, %r12                  /* &A[i] += m*8 */
    add     %r9,  %r13                  /* &C[i] += n*8 */
    cmp     0(%rbp), %r11
    jl      .Li_loop

.Ldone:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
