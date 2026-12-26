    .text
    .globl trmv
    .type   trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8               /* r8 = row pointer = L + i*n */
    xorq    %r9, %r9                /* r9 = i */
    movq    %rdi, %r10
    shlq    $3, %r10                /* r10 = n*8 row stride */

.Lrow_loop:
    leaq    1(%r9), %r11            /* r11 = m = i+1 elements in row */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    xorq    %rax, %rax              /* j = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    leaq    -16(%r11), %rsi         /* rsi = m - 16 */
    cmpq    %rsi, %rax
    jg      .Lk8

.Lk16_body:
    vmovupd (%r8,%rax,8),    %ymm2
    vmovupd 32(%r8,%rax,8),  %ymm3
    vmovupd 64(%r8,%rax,8),  %ymm4
    vmovupd 96(%r8,%rax,8),  %ymm5
    vmulpd  (%rdx,%rax,8),   %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm7, %ymm7
    addq    $16, %rax
    cmpq    %rsi, %rax
    jle     .Lk16_body

.Lk8:
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    /* ---- one block of 8 ---- */
    leaq    -8(%r11), %rsi
    cmpq    %rsi, %rax
    jg      .Lk4
    vmovupd (%r8,%rax,8),    %ymm2
    vmovupd 32(%r8,%rax,8),  %ymm3
    vmulpd  (%rdx,%rax,8),   %ymm2, %ymm2
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax

.Lk4:
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- one block of 4 ---- */
    leaq    -4(%r11), %rsi
    cmpq    %rsi, %rax
    jg      .Lhsum
    vmovupd (%r8,%rax,8),  %ymm2
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax

.Lhsum:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* ---- scalar tail: j = rax .. m-1 (at most 3) ---- */
.Ltail_loop:
    cmpq    %r11, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail_loop

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)

    addq    %r10, %r8
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
