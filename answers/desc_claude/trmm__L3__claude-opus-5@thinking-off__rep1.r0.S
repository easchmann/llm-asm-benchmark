    .text
    .globl trmm
    .type trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * B := alpha * (A^T * B),  A unit lower triangular (m x m), B (m x n)
 *
 * result row i = alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:] )
 *
 * Iterating i = 0..m-1 upward is safe: row i only reads rows k > i,
 * which have not been modified yet.
 *
 * Register allocation inside the i loop:
 *   r8  = m
 *   r9  = n
 *   r10 = A base
 *   rbx = n*8 (row stride of B, in bytes)
 *   r12 = i
 *   r13 = &B[i][0]
 *   rcx = &B[i+1][0]
 *   rdx = &A[i+1][i]
 *   r15 = m-1-i   (number of k terms)
 *   r14 = j
 *   rdi = j loop limit
 *   rsi, rax, r11 = scratch (k counter, A ptr, B ptr)
 *   ymm15 = alpha broadcast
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

    vbroadcastsd %xmm0, %ymm15      /* alpha */

    mov     %rdi, %r8               /* m */
    mov     %rsi, %r9               /* n */
    mov     %rdx, %r10              /* A base */
    mov     %rcx, %r13              /* &B[0][0] */

    lea     0(,%r9,8), %rbx         /* row stride bytes = n*8 */

    xor     %r12, %r12              /* i = 0 */

.Li_loop:
    mov     %r8, %rax
    sub     %r12, %rax
    dec     %rax
    mov     %rax, %r15              /* kcnt = m - 1 - i */

    /* rdx = &A[i+1][i] = A + ((i+1)*m + i)*8 */
    lea     1(%r12), %rax
    imul    %r8, %rax
    add     %r12, %rax
    lea     (%r10,%rax,8), %rdx

    lea     (%r13,%rbx), %rcx       /* &B[i+1][0] */

    xor     %r14, %r14              /* j = 0 */

    /* ---------------- 16 columns at a time ---------------- */
    mov     %r9, %rdi
    and     $-16, %rdi
    test    %rdi, %rdi
    jz      .Lj16_done

.Lj16_loop:
    lea     (%r13,%r14,8), %r11
    vmovupd (%r11), %ymm0
    vmovupd 32(%r11), %ymm1
    vmovupd 64(%r11), %ymm2
    vmovupd 96(%r11), %ymm3

    mov     %r15, %rsi
    test    %rsi, %rsi
    jz      .Lk16_done
    mov     %rdx, %rax              /* A ptr -> A[i+1][i] */
    lea     (%rcx,%r14,8), %r11     /* B ptr -> B[i+1][j] */

.Lk16_loop:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%r11), %ymm5
    vmovupd 32(%r11), %ymm6
    vmovupd 64(%r11), %ymm7
    vmovupd 96(%r11), %ymm8
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3
    lea     (%rax,%r8,8), %rax      /* A += m doubles (next row, same col i) */
    add     %rbx, %r11              /* B += n doubles */
    dec     %rsi
    jnz     .Lk16_loop

.Lk16_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    lea     (%r13,%r14,8), %r11
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)
    vmovupd %ymm2, 64(%r11)
    vmovupd %ymm3, 96(%r11)

    add     $16, %r14
    cmp     %rdi, %r14
    jb      .Lj16_loop

.Lj16_done:

    /* ---------------- 4 columns at a time ---------------- */
    mov     %r9, %rdi
    and     $-4, %rdi
    cmp     %rdi, %r14
    jae     .Lj4_done

.Lj4_loop:
    vmovupd (%r13,%r14,8), %ymm0

    mov     %r15, %rsi
    test    %rsi, %rsi
    jz      .Lk4_done
    mov     %rdx, %rax
    lea     (%rcx,%r14,8), %r11

.Lk4_loop:
    vbroadcastsd (%rax), %ymm4
    vmovupd (%r11), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    lea     (%rax,%r8,8), %rax
    add     %rbx, %r11
    dec     %rsi
    jnz     .Lk4_loop

.Lk4_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r14,8)

    add     $4, %r14
    cmp     %rdi, %r14
    jb      .Lj4_loop

.Lj4_done:

    /* ---------------- remaining columns, scalar ---------------- */
    cmp     %r9, %r14
    jae     .Lj1_done

.Lj1_loop:
    vmovsd  (%r13,%r14,8), %xmm0

    mov     %r15, %rsi
    test    %rsi, %rsi
    jz      .Lk1_done
    mov     %rdx, %rax
    lea     (%rcx,%r14,8), %r11

.Lk1_loop:
    vmovsd  (%rax), %xmm4
    vmovsd  (%r11), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    lea     (%rax,%r8,8), %rax
    add     %rbx, %r11
    dec     %rsi
    jnz     .Lk1_loop

.Lk1_done:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)

    inc     %r14
    cmp     %r9, %r14
    jb      .Lj1_loop

.Lj1_done:

    add     %rbx, %r13              /* advance to &B[i+1][0] */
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

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
