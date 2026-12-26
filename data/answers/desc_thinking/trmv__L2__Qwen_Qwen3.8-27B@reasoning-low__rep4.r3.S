    .globl trmv
    .text
    .p2align 4
    .type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13              # r13 = n
    xorl    %ebx, %ebx              # rbx = i = 0

.Lrow_loop:
    # Compute L row pointer: &L[i*n]
    movq    %rbx, %r12
    imulq   %r13, %r12
    leaq    (%rsi, %r12, 8), %r12   # r12 = &L[i][0]

    # count = i + 1
    leaq    1(,%rbx,1), %rax

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # r14 = advancing pointer into x (starts at x[0])
    movq    %rdx, %r14

    # Main vectorized loop: 16 doubles per iteration
    movq    %rax, %r15
    shrq    $4, %r15                # r15 = (i+1) / 16

.Lmain:
    testq   %r15, %r15
    jz      .Ltail

    vmovupd 0(%r12), %ymm4
    vmovupd 0(%r14), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r12), %ymm4
    vmovupd 32(%r14), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r12), %ymm4
    vmovupd 64(%r14), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r12), %ymm4
    vmovupd 96(%r14), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %r12
    addq    $128, %r14
    decq    %r15
    jmp     .Lmain

.Ltail:
    # Scalar tail: (i+1) % 16 remaining elements
    movq    %rax, %r15
    andq    $15, %r15
    vxorpd  %xmm6, %xmm6, %xmm6    # scalar tail accumulator

.Ltail_loop:
    testq   %r15, %r15
    jz      .Lreduce
    vmovsd  0(%r12), %xmm4
    vmovsd  0(%r14), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    addq    $8, %r12
    addq    $8, %r14
    decq    %r15
    jmp     .Ltail_loop

.Lreduce:
    # Combine 4 YMM accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of 4 doubles in ymm0
    vextractf128 $1, %ymm0, %xmm1
    addpd   %xmm1, %xmm0            # [s0+s2, s1+s3]
    movhlps %xmm0, %xmm1            # [s1+s3, s1+s3]
    addsd   %xmm1, %xmm0            # low = sum of all ymm accumulators

    # Add scalar tail contribution
    addsd   %xmm6, %xmm0

    vzeroupper

    # Store y[i]
    movsd   %xmm0, (%rcx,%rbx,8)

    # Advance to next row
    incq    %rbx
    cmpq    %rbx, %r13
    jl      .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
