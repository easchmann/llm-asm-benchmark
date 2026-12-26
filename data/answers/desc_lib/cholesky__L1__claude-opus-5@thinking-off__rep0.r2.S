    .text
    .globl cholesky
    .type cholesky, @function

/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 *
 * Registers:
 *   rdi = n
 *   rcx = n*8   (row stride in bytes)
 *   r8  = j
 *   r9  = &A[j][0]
 *   r10 = i
 *   r11 = &A[i][0]
 *   rbx = j*8   (byte offset of diagonal / dot-product length in bytes)
 *   xmm3 = L = sqrt(d) for current column j
 */
cholesky:
    pushq   %rbx

    testq   %rdi, %rdi
    jle     .Lok

    movq    %rdi, %rcx
    shlq    $3, %rcx                    /* rcx = n*8 */

    xorl    %r8d, %r8d                  /* j = 0 */
    movq    %rsi, %r9                   /* &A[0][0] */
    xorl    %ebx, %ebx                  /* j*8 = 0 */

.Louter:
/* ---------- d = A[j][j] - sum_{k<j} A[j][k]^2 ---------- */
    movq    %r9, %rax                   /* p   = &A[j][0]            */
    movq    %rbx, %rdx                  /* cnt = j*8 bytes remaining */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    cmpq    $32, %rdx
    jb      .Ld_tail
.Ld_vec:
    vmovupd (%rax), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    subq    $32, %rdx
    cmpq    $32, %rdx
    jae     .Ld_vec

.Ld_tail:
    testq   %rdx, %rdx
    je      .Ld_reduce
.Ld_tail_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    subq    $8, %rdx
    jne     .Ld_tail_loop

.Ld_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0 = sum */

    vmovsd  (%r9,%rbx), %xmm3           /* A[j][j] */
    vsubsd  %xmm0, %xmm3, %xmm3         /* d */

    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm3                /* CF/ZF set if d<=0 or unordered */
    jbe     .Lfail

    vsqrtsd %xmm3, %xmm3, %xmm3         /* L */
    vmovsd  %xmm3, (%r9,%rbx)           /* A[j][j] = L */

/* ---------- rows i = j+1 .. n-1 ---------- */
    leaq    1(%r8), %r10                /* i = j+1 */
    cmpq    %rdi, %r10
    jae     .Lnext_j

    leaq    (%r9,%rcx), %r11            /* &A[j+1][0] */

.Lrow:
    movq    %r11, %rax                  /* p   = &A[i][0] */
    movq    %r9, %rsi                   /* q   = &A[j][0] */
    movq    %rbx, %rdx                  /* cnt = j*8 bytes */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    cmpq    $32, %rdx
    jb      .Lr_tail
.Lr_vec:
    vmovupd (%rax), %ymm2
    vmovupd (%rsi), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rax
    addq    $32, %rsi
    subq    $32, %rdx
    cmpq    $32, %rdx
    jae     .Lr_vec

.Lr_tail:
    testq   %rdx, %rdx
    je      .Lr_reduce
.Lr_tail_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rsi
    subq    $8, %rdx
    jne     .Lr_tail_loop

.Lr_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0 = dot */

    vmovsd  (%r11,%rbx), %xmm2          /* A[i][j] */
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rbx)

    addq    %rcx, %r11                  /* next row */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

.Lnext_j:
    addq    %rcx, %r9                   /* &A[j+1][0] */
    addq    $8, %rbx                    /* (j+1)*8 */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Louter

.Lok:
    xorl    %eax, %eax
    vzeroupper
    popq    %rbx
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    popq    %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
