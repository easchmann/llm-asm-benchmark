    .text
    .globl  trmm
    .type   trmm, @function

/*  void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *      rdi  = m
 *      rsi  = n
 *      xmm0 = alpha
 *      rdx  = A   (m x m, row-major, unit lower triangular)
 *      rcx  = B   (m x n, row-major, read and written)
 *
 *  Computes, for i = 0 .. m-1 :
 *      B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 *  Rows are processed with i ascending; row i reads only rows k > i,
 *  which have not been written yet, so this matches the reference
 *  C loop nest exactly (the diagonal of A is treated as 1 and the
 *  upper part of A is never touched).
 *
 *  Register usage inside the i-loop:
 *      r8   = i
 *      r9   = n            (B row stride in elements)
 *      r10  = &A[(i+1)*m + i]      column-i pointer, stride m
 *      r11  = &B[(i+1)*n]          first source row of B
 *      r12  = &B[i*n]              destination row
 *      r13  = m - i - 1            number of k iterations
 *      r14  = m            (A column stride in elements)
 *      r15  = A base
 *      rbx  = B base
 *      rcx  = j
 *      rax, rdx, rsi, rdi, rbp = scratch in the j/k loops
 *      ymm15 = alpha broadcast
 */

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* alpha in every lane */

    mov     %rdi, %r14              /* m */
    mov     %rsi, %r9               /* n */
    mov     %rdx, %r15              /* A base */
    mov     %rcx, %rbx              /* B base */

    xor     %r8, %r8                /* i = 0 */

.Li_loop:
    /* r12 = &B[i*n] */
    mov     %r8, %rax
    imul    %r9, %rax
    lea     (%rbx,%rax,8), %r12

    /* r11 = &B[(i+1)*n] */
    lea     (%r12,%r9,8), %r11

    /* r10 = &A[(i+1)*m + i] */
    lea     1(%r8), %rax
    imul    %r14, %rax
    add     %r8, %rax
    lea     (%r15,%rax,8), %r10

    /* r13 = m - i - 1   (>= 0) */
    mov     %r14, %r13
    sub     %r8, %r13
    sub     $1, %r13

    xor     %rcx, %rcx              /* j = 0 */

    /* ================= 16 columns per pass ================= */
    mov     %r9, %rdx
    and     $-16, %rdx
    test    %rdx, %rdx
    je      .Lj8_check

.Lj16_loop:
    lea     (%r12,%rcx,8), %rax
    vmovupd   (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmovupd 64(%rax), %ymm2
    vmovupd 96(%rax), %ymm3

    test    %r13, %r13
    jle     .Lj16_store

    mov     %r13, %rsi              /* k counter  */
    mov     %r10, %rdi              /* A pointer  */
    lea     (%r11,%rcx,8), %rbp     /* B pointer  */

.Lj16_k:
    vbroadcastsd (%rdi), %ymm4
    vmovupd   (%rbp), %ymm5
    vmovupd 32(%rbp), %ymm6
    vmovupd 64(%rbp), %ymm7
    vmovupd 96(%rbp), %ymm8
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3
    lea     (%rdi,%r14,8), %rdi
    lea     (%rbp,%r9,8), %rbp
    sub     $1, %rsi
    jg      .Lj16_k

.Lj16_store:
    lea     (%r12,%rcx,8), %rax
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0,   (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)

    add     $16, %rcx
    cmp     %rdx, %rcx
    jb      .Lj16_loop

    /* ================= 8 columns ================= */
.Lj8_check:
    mov     %r9, %rdx
    sub     %rcx, %rdx
    cmp     $8, %rdx
    jb      .Lj4_check

    lea     (%r12,%rcx,8), %rax
    vmovupd   (%rax), %ymm0
    vmovupd 32(%rax), %ymm1

    test    %r13, %r13
    jle     .Lj8_store

    mov     %r13, %rsi
    mov     %r10, %rdi
    lea     (%r11,%rcx,8), %rbp
.Lj8_k:
    vbroadcastsd (%rdi), %ymm4
    vmovupd   (%rbp), %ymm5
    vmovupd 32(%rbp), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    lea     (%rdi,%r14,8), %rdi
    lea     (%rbp,%r9,8), %rbp
    sub     $1, %rsi
    jg      .Lj8_k

.Lj8_store:
    lea     (%r12,%rcx,8), %rax
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0,   (%rax)
    vmovupd %ymm1, 32(%rax)
    add     $8, %rcx

    /* ================= 4 columns ================= */
.Lj4_check:
    mov     %r9, %rdx
    sub     %rcx, %rdx
    cmp     $4, %rdx
    jb      .Lj1_check

    lea     (%r12,%rcx,8), %rax
    vmovupd (%rax), %ymm0

    test    %r13, %r13
    jle     .Lj4_store

    mov     %r13, %rsi
    mov     %r10, %rdi
    lea     (%r11,%rcx,8), %rbp
.Lj4_k:
    vbroadcastsd (%rdi), %ymm4
    vmovupd (%rbp), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    lea     (%rdi,%r14,8), %rdi
    lea     (%rbp,%r9,8), %rbp
    sub     $1, %rsi
    jg      .Lj4_k

.Lj4_store:
    lea     (%r12,%rcx,8), %rax
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $4, %rcx

    /* ================= leftover scalar columns ================= */
.Lj1_check:
    cmp     %r9, %rcx
    jae     .Li_next

.Lj1_loop:
    lea     (%r12,%rcx,8), %rax
    vmovsd  (%rax), %xmm0

    test    %r13, %r13
    jle     .Lj1_store

    mov     %r13, %rsi
    mov     %r10, %rdi
    lea     (%r11,%rcx,8), %rbp
.Lj1_k:
    vmovsd  (%rdi), %xmm4
    vmovsd  (%rbp), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    lea     (%rdi,%r14,8), %rdi
    lea     (%rbp,%r9,8), %rbp
    sub     $1, %rsi
    jg      .Lj1_k

.Lj1_store:
    lea     (%r12,%rcx,8), %rax
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $1, %rcx
    cmp     %r9, %rcx
    jb      .Lj1_loop

.Li_next:
    add     $1, %r8
    cmp     %r14, %r8
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
