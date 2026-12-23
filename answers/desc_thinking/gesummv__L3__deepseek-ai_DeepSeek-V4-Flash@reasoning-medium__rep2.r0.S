/* gesummv: y = alpha * A * x + beta * B * x
   n:         rdi
   alpha:     xmm0
   beta:      xmm1
   A:         rdx
   B:         rcx
   tmp:       r8  (unused, scartch)
   x:         r9
   y:         16(%rbp) (after saving rbp)
*/
.globl gesummv
gesummv:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved / unused registers */
    movq  %rdi, %r10          /* n */
    movq  %rdx, %r11          /* A */
    movq  %rcx, %r12          /* B */
    movq  %r8,  %r13          /* tmp (not used) */
    movq  %r9,  %r14          /* x */
    movq  16(%rbp), %r15      /* y */
    vmovapd %xmm0, %xmm10     /* alpha */
    vmovapd %xmm1, %xmm11     /* beta */

    xorq  %rbx, %rbx          /* i = 0 */
    jmp .Lrow_loop

.Lrow_loop:
    cmpq  %r10, %rbx
    jae   .Lend               /* if i >= n -> done */

    /* row pointers: A + i*n, B + i*n */
    movq  %rbx, %rax
    imulq %r10, %rax
    leaq  (%r11,%rax,8), %rdi /* rdi = &A[i*n] */
    leaq  (%r12,%rax,8), %rsi /* rsi = &B[i*n] */

    /* vector accumulators for A·x and B·x */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    /* vector loop (4 doubles at a time) */
    xorl  %ecx, %ecx          /* j = 0 */
    movq  %r10, %rax
    subq  $3, %rax            /* n-3 */
    cmpq  %rax, %rcx
    jge   .Ltail_start        /* if j >= n-3 signed, skip loop */

.Lloop4:
    vmovupd (%rdi,%rcx,8), %ymm2   /* A[j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm3   /* B[j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm4   /* x[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0    /* sumA += A*x */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1    /* sumB += B*x */
    addq    $4, %rcx
    movq    %r10, %rax
    subq    $3, %rax
    cmpq    %rax, %rcx
    jl      .Lloop4

.Ltail_start:
    /* horizontal sum of ymm0 -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0

    /* horizontal sum of ymm1 -> xmm1[0] */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm1

    /* scalar tail */
    cmpq    %r10, %rcx
    jae     .Lcompute_y       /* if j >= n, done */
.Ltail_loop:
    movsd   (%rdi,%rcx,8), %xmm2   /* A[j] */
    movsd   (%r14,%rcx,8), %xmm3   /* x[j] */
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0           /* sumA += A[j]*x[j] */

    movsd   (%rsi,%rcx,8), %xmm2   /* B[j] */
    movsd   (%r14,%rcx,8), %xmm3   /* x[j] */
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1           /* sumB += B[j]*x[j] */

    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Ltail_loop

.Lcompute_y:
    /* y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
