    .text
    .globl cholesky
    .type cholesky, @function

/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 *
 * Register plan:
 *   rdi = n
 *   rcx = n*8 (row stride in bytes)
 *   r8  = j
 *   r9  = &A[j][0]
 *   r10 = i
 *   r11 = &A[i][0]
 *   xmm3 = L = sqrt(d) for current column j
 */
cholesky:
    testq   %rdi, %rdi
    jle     .Lok

    movq    %rdi, %rcx
    shlq    $3, %rcx                    /* rcx = n*8 */

    xorl    %r8d, %r8d                  /* j = 0 */
    movq    %rsi, %r9                   /* &A[0][0] */

.Louter:
/* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
    movq    %r9, %rax                   /* p = &A[j][0] */
    movq    %r8, %rdx                   /* count = j */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm6, %xmm6, %xmm6

    cmpq    $4, %rdx
    jb      .Ld_tail
.Ld_vec:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Ld_vec

.Ld_tail:
    testq   %rdx, %rdx
    je      .Ld_reduce
.Ld_tail_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    decq    %rdx
    jne     .Ld_tail_loop

.Ld_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0 = sum */

    movq    %r8, %rdx
    shlq    $3, %rdx                    /* j*8 */
    vmovsd  (%r9,%rdx), %xmm3           /* A[j][j] */
    vsubsd  %xmm0, %xmm3, %xmm3         /* d */

/* if (!(d > 0)) return j+1  -- jbe also covers unordered (NaN) */
    vcomisd %xmm6, %xmm3
    jbe     .Lfail

    vsqrtsd %xmm3, %xmm3, %xmm3         /* L = sqrt(d) */
    vmovsd  %xmm3, (%r9,%rdx)           /* A[j][j] = L */

/* ---- rows i = j+1 .. n-1 ---- */
    leaq    1(%r8), %r10
    cmpq    %rdi, %r10
    jae     .Lnext_j

    movq    %r9, %r11
    addq    %rcx, %r11                  /* &A[j+1][0] */

.Lrow:
/* dot = sum_{k<j} A[i][k]*A[j][k] */
    movq    %r11, %rax                  /* p = &A[i][0] */
    movq    %r9, %r8                    /* saved below; use separate reg */
    movq    %r9, %rax
    movq    %r11, %rax
    movq    %r9, %rdx                   /* q = &A[j][0] */
    xchgq   %rdx, %rax                  /* rax = &A[i][0]? */
    jmp     .Lrow_fix

.Lrow_fix:
/* Re-setup cleanly: rax = &A[i][0], rdx = &A[j][0], r12 = count */
    movq    %r11, %rax
    movq    %r9, %rdx
    movq    %r8, %rax
    jmp     .Lrow_real

.Lrow_real:
    movq    %r11, %rax                  /* p = &A[i][0] */
    movq    %r9, %rdx                   /* q = &A[j][0] */
    movq    %r8, %rsi                   /* count = j (rsi free: base re-derived from r9) */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    cmpq    $4, %rsi
    jb      .Lr_tail
.Lr_vec:
    vmovupd (%rax), %ymm2
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rsi
    cmpq    $4, %rsi
    jae     .Lr_vec

.Lr_tail:
    testq   %rsi, %rsi
    je      .Lr_reduce
.Lr_tail_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rsi
    jne     .Lr_tail_loop

.Lr_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %r8, %rdx
    shlq    $3, %rdx                    /* j*8 */
    vmovsd  (%r11,%rdx), %xmm2          /* A[i][j] */
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx)

    addq    %rcx, %r11
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_real

.Lnext_j:
    addq    %rcx, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

.Lok:
    xorl    %eax, %eax
    vzeroupper
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
