    .text
    .globl trmm
    .type   trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Processed with i increasing: row i only reads rows k > i, which are
 * still original at that time, so the in-place update is valid.
 */
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    /* broadcast alpha into ymm15 */
    vbroadcastsd %xmm0, %ymm15

    movq    %rsi, %r14              /* n */
    movq    %rsi, %r15
    shlq    $3, %r15                /* rowbytes = n*8 */

    xorq    %r8, %r8                /* i = 0 */
    movq    %rcx, %r9               /* Brow_i = B + i*rowbytes */

.Li_loop:
    /* ---- Phase 1: row_i += sum_{k>i} A[k][i] * row_k ---- */

    /* r10 = &A[i+1][i] = A + ((i+1)*m + i)*8 */
    leaq    1(%r8), %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r10

    /* r11 = &B[i+1][0] */
    leaq    (%r9,%r15), %r11

    /* r12 = number of k values = m - 1 - i */
    movq    %rdi, %r12
    decq    %r12
    subq    %r8, %r12
    jle     .Lscale                 /* last row: nothing to accumulate */

    /* Blocked over j to keep row i's accumulators in registers.
       Block of 16 doubles (4 ymm) at a time. */
    xorq    %rbx, %rbx              /* j = 0 */

    movq    %r14, %rbp
    subq    $16, %rbp               /* n - 16 */
    js      .Lj_tail_setup

.Lj16_loop:
    leaq    (%r9,%rbx,8), %rax      /* &B[i][j] */
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vmovupd 64(%rax), %ymm2
    vmovupd 96(%rax), %ymm3

    movq    %r10, %r13              /* &A[k][i] */
    leaq    (%r11,%rbx,8), %rcx     /* &B[k][j] */
    movq    %r12, %rax              /* k count */

.Lk16_loop:
    vbroadcastsd (%r13), %ymm4
    vmovupd (%rcx), %ymm5
    vmovupd 32(%rcx), %ymm6
    vmovupd 64(%rcx), %ymm7
    vmovupd 96(%rcx), %ymm8
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm6, %ymm1
    vfmadd231pd %ymm4, %ymm7, %ymm2
    vfmadd231pd %ymm4, %ymm8, %ymm3
    leaq    (%r13,%rdi,8), %r13     /* next row of A: += m*8 */
    addq    %r15, %rcx              /* next row of B */
    decq    %rax
    jnz     .Lk16_loop

    leaq    (%r9,%rbx,8), %rax
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)

    addq    $16, %rbx
    cmpq    %rbp, %rbx
    jle     .Lj16_loop

.Lj_tail_setup:
    /* remaining: j .. n-1, count = n - j */
    movq    %r14, %rbp
    subq    %rbx, %rbp              /* rem */
    jle     .Lrow_done

    cmpq    $4, %rbp
    jl      .Lj1_loop

.Lj4_loop:
    leaq    (%r9,%rbx,8), %rax
    vmovupd (%rax), %ymm0

    movq    %r10, %r13
    leaq    (%r11,%rbx,8), %rcx
    movq    %r12, %rax

.Lk4_loop:
    vbroadcastsd (%r13), %ymm4
    vmovupd (%rcx), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    leaq    (%r13,%rdi,8), %r13
    addq    %r15, %rcx
    decq    %rax
    jnz     .Lk4_loop

    leaq    (%r9,%rbx,8), %rax
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $4, %rbx
    subq    $4, %rbp
    cmpq    $4, %rbp
    jge     .Lj4_loop

    testq   %rbp, %rbp
    jle     .Lrow_done

.Lj1_loop:
    leaq    (%r9,%rbx,8), %rax
    vmovsd  (%rax), %xmm0

    movq    %r10, %r13
    leaq    (%r11,%rbx,8), %rcx
    movq    %r12, %rax

.Lk1_loop:
    vmovsd  (%r13), %xmm4
    vmovsd  (%rcx), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    leaq    (%r13,%rdi,8), %r13
    addq    %r15, %rcx
    decq    %rax
    jnz     .Lk1_loop

    leaq    (%r9,%rbx,8), %rax
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %rbx
    decq    %rbp
    jnz     .Lj1_loop

.Lrow_done:
    /* restore rcx (clobbered) -- not needed, B base recomputed from r9 */
    addq    %r15, %r9               /* next row of B */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop
    jmp     .Lfinish

.Lscale:
    /* Last row (i = m-1): just scale row i by alpha. */
    xorq    %rbx, %rbx
    movq    %r14, %rbp
    subq    $4, %rbp
    js      .Ls1_setup

.Ls4_loop:
    leaq    (%r9,%rbx,8), %rax
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $4, %rbx
    cmpq    %rbp, %rbx
    jle     .Ls4_loop

.Ls1_setup:
    cmpq    %r14, %rbx
    jge     .Lrow_done

.Ls1_loop:
    leaq    (%r9,%rbx,8), %rax
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Ls1_loop
    jmp     .Lrow_done

.Lfinish:
    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
