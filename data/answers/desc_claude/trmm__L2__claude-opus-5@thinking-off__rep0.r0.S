    .text
    .globl trmm
    .type trmm, @function

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * B = alpha * A^T * B, A unit lower triangular (m x m), B is m x n.
 *
 * B_out[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Processing i ascending is safe: row i of output uses rows >= i of input,
 * and only row i is modified at step i.
 */
trmm:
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

    /* broadcast alpha into ymm15 */
    vbroadcastsd %xmm0, %ymm15

    mov     %rdi, %r8          /* m */
    mov     %rsi, %r9          /* n */
    mov     %rdx, %r10         /* A base */
    mov     %rcx, %r11         /* B base */

    xor     %r12, %r12         /* i = 0 */

.Li_loop:
    /* rbx = &B[i][0] = B + i*n*8 */
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r11,%rax,8), %rbx

    /* r13 = &A[i+1][i] = A + ((i+1)*m + i)*8  (column i, row i+1) */
    lea     1(%r12), %rax
    imul    %r8, %rax
    add     %r12, %rax
    lea     (%r10,%rax,8), %r13

    /* r14 = number of k iterations = m - 1 - i */
    mov     %r8, %r14
    dec     %r14
    sub     %r12, %r14         /* may be 0 */

    /* ---- j loop over columns, 16 at a time ---- */
    xor     %r15, %r15         /* j = 0 */

    mov     %r9, %rax
    and     $-16, %rax         /* n16 = n & ~15 */
    test    %rax, %rax
    jz      .Lj16_done

.Lj16_loop:
    lea     (%rbx,%r15,8), %rcx        /* &B[i][j] */
    vmovupd (%rcx), %ymm0
    vmovupd 32(%rcx), %ymm1
    vmovupd 64(%rcx), %ymm2
    vmovupd 96(%rcx), %ymm3

    test    %r14, %r14
    jz      .Lj16_store

    mov     %r14, %rdx                 /* k count */
    mov     %r13, %rsi                 /* &A[k][i] */
    /* rdi = &B[k][j] for k = i+1 : = &B[i][j] + n*8 */
    lea     (%rcx,%r9,8), %rdi

.Lj16_k:
    vbroadcastsd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmovupd 32(%rdi), %ymm6
    vmovupd 64(%rdi), %ymm7
    vmovupd 96(%rdi), %ymm8
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3
    lea     (%rsi,%r8,8), %rsi         /* next row of A: += m */
    lea     (%rdi,%r9,8), %rdi         /* next row of B: += n */
    dec     %rdx
    jnz     .Lj16_k

.Lj16_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rcx)
    vmovupd %ymm1, 32(%rcx)
    vmovupd %ymm2, 64(%rcx)
    vmovupd %ymm3, 96(%rcx)

    add     $16, %r15
    mov     %r9, %rax
    and     $-16, %rax
    cmp     %rax, %r15
    jb      .Lj16_loop

.Lj16_done:
    /* ---- 4-wide tail ---- */
    mov     %r9, %rax
    and     $-4, %rax                  /* n4 = n & ~3 */
    cmp     %rax, %r15
    jae     .Lj4_done

.Lj4_loop:
    lea     (%rbx,%r15,8), %rcx
    vmovupd (%rcx), %ymm0

    test    %r14, %r14
    jz      .Lj4_store

    mov     %r14, %rdx
    mov     %r13, %rsi
    lea     (%rcx,%r9,8), %rdi

.Lj4_k:
    vbroadcastsd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    lea     (%rsi,%r8,8), %rsi
    lea     (%rdi,%r9,8), %rdi
    dec     %rdx
    jnz     .Lj4_k

.Lj4_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)

    add     $4, %r15
    mov     %r9, %rax
    and     $-4, %rax
    cmp     %rax, %r15
    jb      .Lj4_loop

.Lj4_done:
    /* ---- scalar tail ---- */
    cmp     %r9, %r15
    jae     .Lj_end

.Lj1_loop:
    lea     (%rbx,%r15,8), %rcx
    vmovsd  (%rcx), %xmm0

    test    %r14, %r14
    jz      .Lj1_store

    mov     %r14, %rdx
    mov     %r13, %rsi
    lea     (%rcx,%r9,8), %rdi

.Lj1_k:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdi), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    lea     (%rsi,%r8,8), %rsi
    lea     (%rdi,%r9,8), %rdi
    dec     %rdx
    jnz     .Lj1_k

.Lj1_store:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)

    inc     %r15
    cmp     %r9, %r15
    jb      .Lj1_loop

.Lj_end:
    inc     %r12
    cmp     %r8, %r12
    jb      .Li_loop

    vzeroupper

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
