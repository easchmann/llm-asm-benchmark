    .text
    .globl trmm
    .type   trmm, @function

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m
 *   rsi = n
 *   xmm0 = alpha
 *   rdx = A   (m x m, row-major, unit lower triangular; only A[k][i], k>i used)
 *   rcx = B   (m x n, row-major, in/out)
 *
 * for i = 0 .. m-1:
 *   for j = 0 .. n-1:
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Rows are processed in increasing i, and row i only reads rows k > i, which
 * have not been written yet, so a plain in-place sweep is correct.
 */

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* broadcast alpha before ymm0 gets reused */
    vbroadcastsd %xmm0, %ymm15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r8
    shl     $3, %r8                 /* r8 = m*8  : A row stride in bytes */
    mov     %rsi, %r9
    shl     $3, %r9                 /* r9 = n*8  : B row stride in bytes */

    xor     %r10, %r10              /* i = 0 */
    mov     %rcx, %r11              /* r11 = &B[i][0] */

/* ------------------------------------------------------------------ */
.Louter:
    /* rbx = &A[i+1][i] = A + (i+1)*m*8 + i*8 */
    mov     %r10, %rax
    inc     %rax
    imul    %r8, %rax
    add     %rdx, %rax
    lea     (%rax,%r10,8), %rbx

    /* r12 = number of k iterations = m-1-i */
    mov     %rdi, %r12
    dec     %r12
    sub     %r10, %r12

    mov     %rsi, %r13              /* r13 = remaining columns */
    mov     %r11, %r14              /* r14 = &B[i][j] (moving) */

/* ---------------- 16 columns at a time ---------------- */
.Lb16:
    cmp     $16, %r13
    jl      .Lb8
    vmovupd (%r14), %ymm0
    vmovupd 32(%r14), %ymm1
    vmovupd 64(%r14), %ymm2
    vmovupd 96(%r14), %ymm3
    mov     %r12, %rax
    test    %rax, %rax
    jle     .Lb16s
    mov     %rbx, %r15              /* &A[k][i] */
    lea     (%r14,%r9), %rbp        /* &B[k][j], k = i+1 */
.Lb16k:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rbp), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%rbp), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    add     %r8, %r15
    add     %r9, %rbp
    dec     %rax
    jnz     .Lb16k
.Lb16s:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%r14)
    vmovupd %ymm1, 32(%r14)
    vmovupd %ymm2, 64(%r14)
    vmovupd %ymm3, 96(%r14)
    add     $128, %r14
    sub     $16, %r13
    jmp     .Lb16

/* ---------------- 8 columns ---------------- */
.Lb8:
    cmp     $8, %r13
    jl      .Lb4
    vmovupd (%r14), %ymm0
    vmovupd 32(%r14), %ymm1
    mov     %r12, %rax
    test    %rax, %rax
    jle     .Lb8s
    mov     %rbx, %r15
    lea     (%r14,%r9), %rbp
.Lb8k:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rbp), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    add     %r8, %r15
    add     %r9, %rbp
    dec     %rax
    jnz     .Lb8k
.Lb8s:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r14)
    vmovupd %ymm1, 32(%r14)
    add     $64, %r14
    sub     $8, %r13

/* ---------------- 4 columns ---------------- */
.Lb4:
    cmp     $4, %r13
    jl      .Lb1
    vmovupd (%r14), %ymm0
    mov     %r12, %rax
    test    %rax, %rax
    jle     .Lb4s
    mov     %rbx, %r15
    lea     (%r14,%r9), %rbp
.Lb4k:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rbp), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     %r8, %r15
    add     %r9, %rbp
    dec     %rax
    jnz     .Lb4k
.Lb4s:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    add     $32, %r14
    sub     $4, %r13

/* ---------------- scalar tail ---------------- */
.Lb1:
    test    %r13, %r13
    jle     .Lnext
.Lb1loop:
    vmovsd  (%r14), %xmm0
    mov     %r12, %rax
    test    %rax, %rax
    jle     .Lb1s
    mov     %rbx, %r15
    lea     (%r14,%r9), %rbp
.Lb1k:
    vmovsd  (%r15), %xmm4
    vmulsd  (%rbp), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     %r8, %r15
    add     %r9, %rbp
    dec     %rax
    jnz     .Lb1k
.Lb1s:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14)
    add     $8, %r14
    dec     %r13
    jnz     .Lb1loop

.Lnext:
    add     %r9, %r11               /* next row of B */
    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter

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
