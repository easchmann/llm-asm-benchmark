    .text
    .globl trmm
    .type trmm, @function

/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * rdi = m
 * rsi = n
 * xmm0 = alpha
 * rdx = A  (m x m, row-major)
 * rcx = B  (m x n, row-major)
 *
 * for i = 0 .. m-1:
 *     for j = 0 .. n-1:
 *         B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * A is unit lower triangular: only entries A[k][i] with k > i are read.
 */

trmm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Trivial exits */
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* Broadcast alpha into ymm15 */
    vbroadcastsd %xmm0, %ymm15

    mov     %rdi, %r8               /* r8  = m */
    mov     %rsi, %r9               /* r9  = n */
    mov     %rdx, %r10              /* r10 = A base */
    mov     %rcx, %r11              /* r11 = B base */

    lea     0(,%r9,8), %r12         /* r12 = n*8  = B row stride in bytes */
    lea     0(,%r8,8), %r13         /* r13 = m*8  = A row stride in bytes */

    xor     %r14, %r14              /* r14 = i */
    mov     %r11, %r15              /* r15 = &B[i][0] */

/* ===================== loop over rows i ===================== */
.Lrow_loop:
    /*
     * Accumulate into B row i:  Bi[j] += A[k][i]*B[k][j] for k=i+1..m-1
     * Then scale Bi[j] by alpha.
     */

    mov     %r14, %rax
    inc     %rax                    /* rax = k = i+1 */
    cmp     %r8, %rax
    jge     .Lscale_row             /* no k rows -> just scale */

    /* rbx = &A[i+1][i] = A + ((i+1)*m + i)*8 */
    mov     %rax, %rbx
    imul    %r13, %rbx              /* (i+1)*m*8 */
    lea     (%r10,%rbx), %rbx
    lea     (%rbx,%r14,8), %rbx     /* + i*8 */

    /* rdx = &B[i+1][0] = B + (i+1)*n*8 = &B[i][0] + n*8 */
    lea     (%r15,%r12), %rdx

    mov     %rax, %rcx              /* rcx = k */

.Lk_loop:
    /* a = A[k][i] broadcast */
    vbroadcastsd (%rbx), %ymm14

    mov     %r15, %rdi              /* dst = &B[i][0] */
    mov     %rdx, %rsi              /* src = &B[k][0] */
    mov     %r9, %rax               /* remaining columns */

    cmp     $16, %rax
    jl      .Lk_tail8

.Lk_16:
    vmovupd 0(%rdi),   %ymm0
    vmovupd 32(%rdi),  %ymm1
    vmovupd 64(%rdi),  %ymm2
    vmovupd 96(%rdi),  %ymm3

    vmovupd 0(%rsi),   %ymm4
    vmovupd 32(%rsi),  %ymm5
    vmovupd 64(%rsi),  %ymm6
    vmovupd 96(%rsi),  %ymm7

    vmulpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm14, %ymm5, %ymm5
    vmulpd  %ymm14, %ymm6, %ymm6
    vmulpd  %ymm14, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    vmovupd %ymm0, 0(%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)

    add     $128, %rdi
    add     $128, %rsi
    sub     $16, %rax
    cmp     $16, %rax
    jge     .Lk_16

.Lk_tail8:
    cmp     $8, %rax
    jl      .Lk_tail4

    vmovupd 0(%rdi),  %ymm0
    vmovupd 32(%rdi), %ymm1
    vmovupd 0(%rsi),  %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm14, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm0, 0(%rdi)
    vmovupd %ymm1, 32(%rdi)

    add     $64, %rdi
    add     $64, %rsi
    sub     $8, %rax

.Lk_tail4:
    cmp     $4, %rax
    jl      .Lk_tail2

    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rax

.Lk_tail2:
    cmp     $2, %rax
    jl      .Lk_tail1

    vmovupd (%rdi), %xmm0
    vmovupd (%rsi), %xmm4
    vmulpd  %xmm14, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)

    add     $16, %rdi
    add     $16, %rsi
    sub     $2, %rax

.Lk_tail1:
    test    %rax, %rax
    jle     .Lk_next

    vmovsd  (%rdi), %xmm0
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

.Lk_next:
    add     %r13, %rbx              /* A pointer: next row of A (same column i) */
    add     %r12, %rdx              /* B pointer: next row of B */
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lk_loop

/* ---------------- scale row i by alpha ---------------- */
.Lscale_row:
    mov     %r15, %rdi
    mov     %r9, %rax

    cmp     $16, %rax
    jl      .Ls_tail8

.Ls_16:
    vmovupd 0(%rdi),   %ymm0
    vmovupd 32(%rdi),  %ymm1
    vmovupd 64(%rdi),  %ymm2
    vmovupd 96(%rdi),  %ymm3
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, 0(%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)
    add     $128, %rdi
    sub     $16, %rax
    cmp     $16, %rax
    jge     .Ls_16

.Ls_tail8:
    cmp     $8, %rax
    jl      .Ls_tail4
    vmovupd 0(%rdi),  %ymm0
    vmovupd 32(%rdi), %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, 0(%rdi)
    vmovupd %ymm1, 32(%rdi)
    add     $64, %rdi
    sub     $8, %rax

.Ls_tail4:
    cmp     $4, %rax
    jl      .Ls_tail2
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $4, %rax

.Ls_tail2:
    cmp     $2, %rax
    jl      .Ls_tail1
    vmovupd (%rdi), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)
    add     $16, %rdi
    sub     $2, %rax

.Ls_tail1:
    test    %rax, %rax
    jle     .Lrow_next
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

.Lrow_next:
    add     %r12, %r15              /* &B[i+1][0] */
    inc     %r14
    cmp     %r8, %r14
    jl      .Lrow_loop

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
