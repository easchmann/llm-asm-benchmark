    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12          /* m */
    movq %rsi, %r13          /* n */
    movq %rdx, %rbx          /* A */
    movq %rcx, %r14          /* s */
    movq %r8,  %r15          /* q */
    movq %r9,  %rbp          /* p */
    movq 56(%rsp), %r10      /* r (after 6 pushes + return address) */

    /* Zero out s[0..m-1] */
    vxorps %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          /* j = 0 */
.Lzero_loop:
    cmpq %r12, %rcx
    jge .Lzero_done
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg  .Lzero_tail
    vmovupd %ymm0, (%r14,%rcx,8)
    addq $4, %rcx
    jmp .Lzero_loop
.Lzero_tail:
    vmovsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    jmp .Lzero_loop
.Lzero_done:

    /* Main loop over rows (i = 0..n-1) */
    xorl %r11d, %r11d        /* i = 0 */
.Lrow_loop:
    cmpq %r13, %r11
    jge .Ldone

    /* Compute pointer to row i: A + i*m*8 */
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax            /* multiply by 8 */
    addq %rbx, %rax          /* rax = &A[i][0] */

    /* Load r[i] and broadcast into ymm5 */
    vmovsd (%r10,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* Initialize accumulators: ymm2 for vector sum, xmm6 for scalar tail */
    vxorps %ymm2, %ymm2, %ymm2
    vxorps %xmm6, %xmm6, %xmm6

    /* Inner loop over columns (j = 0..m-1) */
    xorl %ecx, %ecx          /* j = 0 */
.Lcol_loop:
    cmpq %r12, %rcx
    jge .Lrow_end
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg  .Lcol_tail

    /* Vector part: process 4 doubles */
    vmovupd (%rax,%rcx,8), %ymm0   /* A[j..j+3] */
    vmovupd (%rbp,%rcx,8), %ymm1   /* p[j..j+3] */
    vmulpd %ymm0, %ymm1, %ymm3     /* A*p */
    vaddpd %ymm3, %ymm2, %ymm2     /* q accumulator */

    /* s[j..j+3] += r[i] * A[j..j+3] */
    vmovupd (%r14,%rcx,8), %ymm3
    vmulpd %ymm0, %ymm5, %ymm4     /* r[i]*A */
    vaddpd %ymm4, %ymm3, %ymm3     /* s + r*A */
    vmovupd %ymm3, (%r14,%rcx,8)

    addq $4, %rcx
    jmp .Lcol_loop

.Lcol_tail:
    /* Scalar tail: one element */
    vmovsd (%rax,%rcx,8), %xmm0    /* A[j] */
    vmovsd (%rbp,%rcx,8), %xmm1    /* p[j] */
    vmulsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm3, %xmm6, %xmm6     /* accumulate q */

    /* s[j] += r[i] * A[j] */
    vmovsd (%r14,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm5, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%rcx,8)

    incq %rcx
    jmp .Lcol_loop

.Lrow_end:
    /* Reduce vector accumulator (ymm2) to scalar */
    vextractf128 $1, %ymm2, %xmm3   /* high 128 bits */
    vaddpd %xmm2, %xmm3, %xmm2      /* low + high */
    vhaddpd %xmm2, %xmm2, %xmm2     /* horizontal add: sum of 4 in low lane */
    vaddsd %xmm6, %xmm2, %xmm2      /* add scalar tail */
    vmovsd %xmm2, (%r15,%r11,8)     /* q[i] = sum */

    incq %r11
    jmp .Lrow_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size bicg, .-bicg
