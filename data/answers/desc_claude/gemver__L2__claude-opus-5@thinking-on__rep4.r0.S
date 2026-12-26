/* gemver: A += u1 v1^T + u2 v2^T ; x += beta A^T y + z ; w += alpha A x
 *
 * System V AMD64:
 *   rdi = n            xmm0 = alpha      xmm1 = beta
 *   rsi = A            rdx  = u1         rcx  = v1
 *   r8  = u2           r9   = v2
 *   8(%rsp) = w  16(%rsp) = x  24(%rsp) = y  32(%rsp) = z
 */
    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %rbx          /* w */
    movq    64(%rsp), %r10          /* x */
    movq    72(%rsp), %r11          /* y */
    movq    80(%rsp), %r12          /* z */

    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* alpha x4 */
    vbroadcastsd %xmm1, %ymm14      /* beta  x4 */

    movq    %rdi, %r15
    shlq    $3, %r15                /* row stride in bytes = 8n          */
    movq    %rdi, %r13
    andq    $-4, %r13
    shlq    $3, %r13                /* 4-wide limit  = 8*(n & ~3)        */

/* ---------------- prologue: x = x + z ---------------- */
    xorq    %rax, %rax
.Lz4:
    cmpq    %r13, %rax
    jge     .Lz4e
    vmovupd (%r10,%rax), %ymm0
    vaddpd  (%r12,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    addq    $32, %rax
    jmp     .Lz4
.Lz4e:
.Lz1:
    cmpq    %r15, %rax
    jge     .Lz1e
    vmovsd  (%r10,%rax), %xmm0
    vaddsd  (%r12,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax)
    addq    $8, %rax
    jmp     .Lz1
.Lz1e:

/* --------- fused pass 1: rank-2 update of A  +  x += beta*y[i]*A[i,:] --------- */
    movq    %rsi, %rbp              /* row pointer */
    xorq    %r14, %r14              /* i */
.Lrow1:
    cmpq    %rdi, %r14
    jge     .Lrow1e

    vbroadcastsd (%rdx,%r14,8), %ymm13      /* u1[i] */
    vbroadcastsd (%r8,%r14,8),  %ymm12      /* u2[i] */
    vmovsd  (%r11,%r14,8), %xmm11
    vmulsd  %xmm14, %xmm11, %xmm11          /* beta*y[i] */
    vbroadcastsd %xmm11, %ymm11

    xorq    %rax, %rax
.La4:
    cmpq    %r13, %rax
    jge     .La4e
    vmovupd (%rbp,%rax), %ymm0              /* A[i][j..j+3] */
    vmulpd  (%rcx,%rax), %ymm13, %ymm1      /* u1[i]*v1[j]  */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r9,%rax), %ymm12, %ymm2       /* u2[i]*v2[j]  */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rax)              /* store new A  */
    vmulpd  %ymm11, %ymm0, %ymm0            /* * beta*y[i]  */
    vaddpd  (%r10,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)              /* accumulate x */
    addq    $32, %rax
    jmp     .La4
.La4e:
.La1:
    cmpq    %r15, %rax
    jge     .La1e
    vmovsd  (%rbp,%rax), %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rax), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax)
    vmulsd  %xmm11, %xmm0, %xmm0
    vaddsd  (%r10,%rax), %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax)
    addq    $8, %rax
    jmp     .La1
.La1e:
    addq    %r15, %rbp
    incq    %r14
    jmp     .Lrow1
.Lrow1e:

/* ---------------- pass 2: w += alpha * A * x ---------------- */
    movq    %rdi, %r9
    andq    $-8, %r9
    shlq    $3, %r9                 /* 8-wide limit = 8*(n & ~7) */

    movq    %rsi, %rbp
    xorq    %r14, %r14
.Lrow2:
    cmpq    %rdi, %r14
    jge     .Lrow2e

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax
.Ld8:
    cmpq    %r9, %rax
    jge     .Ld8e
    vmovupd (%rbp,%rax), %ymm1
    vmulpd  (%r10,%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%rbp,%rax), %ymm3
    vmulpd  32(%r10,%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $64, %rax
    jmp     .Ld8
.Ld8e:
    vaddpd  %ymm2, %ymm0, %ymm0
.Ld4:
    cmpq    %r13, %rax
    jge     .Ld4e
    vmovupd (%rbp,%rax), %ymm1
    vmulpd  (%r10,%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .Ld4
.Ld4e:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ld1:
    cmpq    %r15, %rax
    jge     .Ld1e
    vmovsd  (%rbp,%rax), %xmm1
    vmulsd  (%r10,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    jmp     .Ld1
.Ld1e:
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  (%rbx,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r14,8)

    addq    %r15, %rbp
    incq    %r14
    jmp     .Lrow2
.Lrow2e:

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
