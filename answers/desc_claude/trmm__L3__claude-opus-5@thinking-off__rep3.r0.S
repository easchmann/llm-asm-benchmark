    .text
    .globl trmm
    .type   trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 *   B_out[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Row i only reads rows >= i, so updating rows in increasing i order is
 * safe in place.
 */

trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15       /* alpha */

    mov     %rdi, %r8                /* m          */
    mov     %rsi, %r9                /* n          */
    mov     %rdx, %r10               /* A base     */

    lea     0(,%r8,8), %rbx          /* lda bytes = m*8 */
    lea     0(,%r9,8), %r12          /* ldb bytes = n*8 */

    mov     %r9, %r13
    and     $-4, %r13                /* n4 = n & ~3 */

    xor     %r14, %r14               /* i = 0 */
    mov     %rcx, %rbp               /* pBi = &B[i][0] */

.Li_loop:
    /* rdi = &A[i+1][i] = A + (i+1)*lda + i*8 */
    lea     1(%r14), %rax
    imul    %rbx, %rax
    add     %r10, %rax
    lea     (%rax,%r14,8), %rdi

    /* rsi = &B[i+1][0] */
    lea     (%rbp,%r12), %rsi

    /* r15 = kcount = m - 1 - i */
    mov     %r8, %r15
    dec     %r15
    sub     %r14, %r15

    xor     %rcx, %rcx               /* j = 0 */
    test    %r13, %r13
    je      .Lj_tail

/* ---------------- 4 columns at a time ---------------- */
.Lj_vec:
    vmovupd (%rbp,%rcx,8), %ymm0
    test    %r15, %r15
    jle     .Lj_vec_store

    mov     %rdi, %rdx               /* pA */
    lea     (%rsi,%rcx,8), %rax      /* pB */
    mov     %r15, %r11               /* kleft */

.Lk_vec:
    vbroadcastsd (%rdx), %ymm1
    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add     %rbx, %rdx
    add     %r12, %rax
    dec     %r11
    jne     .Lk_vec

.Lj_vec_store:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)

    add     $4, %rcx
    cmp     %r13, %rcx
    jb      .Lj_vec

/* ---------------- leftover columns ---------------- */
.Lj_tail:
    cmp     %r9, %rcx
    jae     .Lj_done

.Lj_scalar:
    vmovsd  (%rbp,%rcx,8), %xmm0
    test    %r15, %r15
    jle     .Lj_sc_store

    mov     %rdi, %rdx
    lea     (%rsi,%rcx,8), %rax
    mov     %r15, %r11

.Lk_sc:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rax), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    add     %rbx, %rdx
    add     %r12, %rax
    dec     %r11
    jne     .Lk_sc

.Lj_sc_store:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rcx,8)

    inc     %rcx
    cmp     %r9, %rcx
    jb      .Lj_scalar

.Lj_done:
    add     %r12, %rbp               /* advance to next B row */
    inc     %r14
    cmp     %r8, %r14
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

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
