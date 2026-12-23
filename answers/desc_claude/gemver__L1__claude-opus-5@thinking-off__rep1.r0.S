    .text
    .globl  gemver
    .type   gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   rdi  = n
 *   xmm0 = alpha,  xmm1 = beta
 *   rsi  = A
 *   rdx  = u1,  rcx = v1,  r8 = u2,  r9 = v2
 *   16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
 *
 * Register plan after prologue:
 *   rbx = n          r11 = n*8 (row stride in bytes)
 *   rsi = A          r12 = w   r13 = x   r14 = y   r15 = z
 *   rdx = u1         rcx = v1  r8  = u2  -24(%rbp) = v2 (spilled)
 *   rax, rdi, r9, r10 = scratch / loop counters
 *   ymm15 = alpha broadcast, ymm14 = beta broadcast
 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp                   /* scratch area, keeps rsp aligned */

    test    %rdi, %rdi
    jle     .Ldone

    mov     %r9, -24(%rbp)              /* spill v2 */

    mov     %rdi, %rbx                  /* n */
    lea     0(,%rbx,8), %r11            /* n*8 */

    mov     16(%rbp), %r12              /* w */
    mov     24(%rbp), %r13              /* x */
    mov     32(%rbp), %r14              /* y */
    mov     40(%rbp), %r15              /* z */

    vbroadcastsd %xmm0, %ymm15          /* alpha */
    vbroadcastsd %xmm1, %ymm14          /* beta  */

/* ================================================================
 * Loop 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ================================================================ */
    mov     -24(%rbp), %r9              /* v2 */
    xor     %rax, %rax                  /* i = 0 */
    mov     %rsi, %r10                  /* &A[i][0] */

.L1_row:
    vbroadcastsd (%rdx,%rax,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%rax,8),  %ymm1   /* u2[i] */

    xor     %rdi, %rdi                  /* j = 0 */

    mov     %rbx, %rsi                  /* temp: n - 8  (A saved on stack) */
    mov     %r10, -32(%rbp)             /* not needed; placeholder removed */

.L1_j8:
    lea     8(%rdi), %rsi
    cmp     %rbx, %rsi
    jg      .L1_j1
    /* --- 8 doubles per iteration --- */
    vmovupd (%rcx,%rdi,8),   %ymm2      /* v1[j..j+3] */
    vmovupd 32(%rcx,%rdi,8), %ymm3      /* v1[j+4..j+7] */
    vmovupd (%r9,%rdi,8),    %ymm4      /* v2[j..j+3] */
    vmovupd 32(%r9,%rdi,8),  %ymm5      /* v2[j+4..j+7] */
    vmovupd (%r10,%rdi,8),   %ymm6      /* A[i][j..j+3] */
    vmovupd 32(%r10,%rdi,8), %ymm7      /* A[i][j+4..j+7] */
    vfmadd231pd %ymm0, %ymm2, %ymm6     /* += u1[i]*v1[j] */
    vfmadd231pd %ymm0, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm6     /* += u2[i]*v2[j] */
    vfmadd231pd %ymm1, %ymm5, %ymm7
    vmovupd %ymm6, (%r10,%rdi,8)
    vmovupd %ymm7, 32(%r10,%rdi,8)
    mov     %rsi, %rdi
    jmp     .L1_j8

.L1_j1:
    cmp     %rbx, %rdi
    jge     .L1_next
    vmovsd  (%rcx,%rdi,8), %xmm2
    vmovsd  (%r9,%rdi,8),  %xmm4
    vmovsd  (%r10,%rdi,8), %xmm6
    vfmadd231sd %xmm0, %xmm2, %xmm6
    vfmadd231sd %xmm1, %xmm4, %xmm6
    vmovsd  %xmm6, (%r10,%rdi,8)
    inc     %rdi
    jmp     .L1_j1

.L1_next:
    add     %r11, %r10                  /* next row */
    inc     %rax
    cmp     %rbx, %rax
    jl      .L1_row

    /* restore A base pointer into rsi */
    mov     %r10, %rsi
    mov     %rbx, %rax
    imul    %r11, %rax                  /* n*n*8 */
    sub     %rax, %rsi                  /* rsi = A again */

/* ================================================================
 * Loop 2:  x += beta * (A^T * y)
 *
 * Done as a sequence of axpy operations over rows of A:
 *   for j: s = beta*y[j];  for i: x[i] += s * A[j][i]
 * ================================================================ */
    xor     %rax, %rax                  /* j = 0 */
    mov     %rsi, %r10                  /* &A[j][0] */

.L2_row:
    vbroadcastsd (%r14,%rax,8), %ymm0   /* y[j] */
    vmulpd  %ymm14, %ymm0, %ymm0        /* beta*y[j] */

    xor     %rdi, %rdi                  /* i = 0 */

.L2_i8:
    lea     8(%rdi), %r9
    cmp     %rbx, %r9
    jg      .L2_i1
    vmovupd (%r10,%rdi,8),   %ymm2      /* A[j][i..i+3] */
    vmovupd 32(%r10,%rdi,8), %ymm3
    vmovupd (%r13,%rdi,8),   %ymm4      /* x[i..i+3] */
    vmovupd 32(%r13,%rdi,8), %ymm5
    vfmadd231pd %ymm0, %ymm2, %ymm4
    vfmadd231pd %ymm0, %ymm3, %ymm5
    vmovupd %ymm4, (%r13,%rdi,8)
    vmovupd %ymm5, 32(%r13,%rdi,8)
    mov     %r9, %rdi
    jmp     .L2_i8

.L2_i1:
    cmp     %rbx, %rdi
    jge     .L2_next
    vmovsd  (%r10,%rdi,8), %xmm2
    vmovsd  (%r13,%rdi,8), %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, (%r13,%rdi,8)
    inc     %rdi
    jmp     .L2_i1

.L2_next:
    add     %r11, %r10
    inc     %rax
    cmp     %rbx, %rax
    jl      .L2_row

/* ================================================================
 * Loop 2b:  x[i] += z[i]
 * ================================================================ */
    xor     %rdi, %rdi
.L2b_4:
    lea     4(%rdi), %r9
    cmp     %rbx, %r9
    jg      .L2b_1
    vmovupd (%r13,%rdi,8), %ymm0
    vmovupd (%r15,%rdi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rdi,8)
    mov     %r9, %rdi
    jmp     .L2b_4
.L2b_1:
    cmp     %rbx, %rdi
    jge     .L3_init
    vmovsd  (%r13,%rdi,8), %xmm0
    vaddsd  (%r15,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rdi,8)
    inc     %rdi
    jmp     .L2b_1

/* ================================================================
 * Loop 3:  w[i] += alpha * sum_j A[i][j] * x[j]
 * ================================================================ */
.L3_init:
    xor     %rax, %rax                  /* i = 0 */
    mov     %rsi, %r10                  /* &A[i][0] */

.L3_row:
    vxorpd  %ymm8, %ymm8, %ymm8         /* acc0 */
    vxorpd  %ymm9, %ymm9, %ymm9         /* acc1 */
    xor     %rdi, %rdi                  /* j = 0 */

.L3_j8:
    lea     8(%rdi), %r9
    cmp     %rbx, %r9
    jg      .L3_j1
    vmovupd (%r10,%rdi,8),   %ymm2
    vmovupd 32(%r10,%rdi,8), %ymm3
    vmovupd (%r13,%rdi,8),   %ymm4
    vmovupd 32(%r13,%rdi,8), %ymm5
    vfmadd231pd %ymm4, %ymm2, %ymm8
    vfmadd231pd %ymm5, %ymm3, %ymm9
    mov     %r9, %rdi
    jmp     .L3_j8

.L3_j1:
    vaddpd  %ymm9, %ymm8, %ymm8
    /* horizontal sum of ymm8 into xmm8 */
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8

.L3_tail:
    cmp     %rbx, %rdi
    jge     .L3_store
    vmovsd  (%r10,%rdi,8), %xmm2
    vmulsd  (%r13,%rdi,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8
    inc     %rdi
    jmp     .L3_tail

.L3_store:
    vmulsd  %xmm15, %xmm8, %xmm8        /* alpha * dot */
    vaddsd  (%r12,%rax,8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r12,%rax,8)

    add     %r11, %r10
    inc     %rax
    cmp     %rbx, %rax
    jl      .L3_row

.Ldone:
    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
