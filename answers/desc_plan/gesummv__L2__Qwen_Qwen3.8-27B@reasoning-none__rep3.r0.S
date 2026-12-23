/* gesummv - x86-64 AVX2 implementation
 * y = alpha * A * x + beta * B * x
 */
    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbp
    pushq   %rbx
    subq    $16, %rsp
    movsd   %xmm6,  16(%rsp)
    movsd   %xmm7,  24(%rsp)

    movq    %rdi, %r12                # n
    movsd   %xmm0, %xmm6              # alpha
    movsd   %xmm1, %xmm7              # beta
    movq    %rsi, %r11                # A_base
    movq    %rdx, %r10                # B_base
    movq    %rcx, %rbp                # tmp_base
    movq    %r8,  %r15                # x_base
    movq    %r9,  %rbx                # y_base

    cmpq    $1, %r12
    jb      .Lexit

    movq    $0, %r13                  # i = 0
    movq    %r11, %r14                # curr_A = A_base
    movq    %r10, %r10                # curr_B = B_base

.Louter:
    cmpq    %r13, %r12
    jae     .Lexit

    # Save i, use r13 for inner loop
    movq    %r13, 32(%rsp)

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5

    # Inner loop pointers
    movq    %r14, %r14
    movq    %r10, %r10
    movq    %r15, %r15
    movq    %r12, %r13                # k = n

.Lvec_loop:
    cmpq    $4, %r13
    jb      .Lscalar_tail
    subq    $4, %r13

    vmovupd (%r15), %ymm1
    addq    $32, %r15

    vmovupd (%r14), %ymm0
    addq    $32, %r14
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    vmovupd (%r10), %ymm0
    addq    $32, %r10
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    jmp     .Lvec_loop

.Lscalar_tail:
    test    %r13, %r13
    je      .Lfinalize

.Lscalar_loop:
    decq    %r13
    movsd   (%r15), %xmm1
    addq    $8, %r15
    movsd   (%r14), %xmm0
    addq    $8, %r14
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    movsd   (%r10), %xmm0
    addq    $8, %r10
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    test    %r13, %r13
    jnz     .Lscalar_loop

.Lfinalize:
    # Reduce acc_a
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    movlpd  %xmm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0       # total_a

    # Reduce acc_b
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    movlpd  %xmm3, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1       # total_b

    # tmp[i] = total_a
    movsd   %xmm0, (%rbp)
    addq    $8, %rbp

    # y[i] = alpha * total_a + beta * total_b
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx

    # Advance pointers for next row
    # step = n * 8
    movq    %r12, %r13
    imulq   $8, %r13
    addq    %r13, %r14                # curr_A += step
    addq    %r13, %r10                # curr_B += step

    # Restore and increment i
    movq    32(%rsp), %r13
    addq    $1, %r13

    jmp     .Louter

.Lexit:
    addq    $16, %rsp
    movsd   16(%rsp), %xmm6
    movsd   24(%rsp), %xmm7
    popq    %rbx
    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
    .size gesummv, .-gesummv
