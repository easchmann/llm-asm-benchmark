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

.Louter:
    cmpq    %r13, %r12
    jae     .Lexit

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5

    # Inner loop pointers
    movq    %r15, %r14                # x_curr
    movq    %r11, %r10                # A_curr
    movq    %r12, %r13                # k = n (remaining count)

.Lvec_loop:
    cmpq    $4, %r13
    jb      .Lscalar_tail
    subq    $4, %r13

    # Load x[0..3]
    vmovupd (%r14), %ymm1
    addq    $32, %r14

    # Load A[0..3], multiply with x, add to acc_a
    vmovupd (%r10), %ymm0
    addq    $32, %r10
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Load B[0..3], multiply with x, add to acc_b
    vmovupd (%r11), %ymm0
    addq    $32, %r11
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
    movsd   (%r14), %xmm1
    addq    $8, %r14

    # A part
    movsd   (%r10), %xmm0
    addq    $8, %r10
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    # B part
    movsd   (%r11), %xmm0
    addq    $8, %r11
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    test    %r13, %r13
    jnz     .Lscalar_loop

.Lfinalize:
    # Reduce acc_a (ymm2) to scalar in xmm0
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $0, %ymm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0       # total_a = vec_sum + scalar_tail

    # Reduce acc_b (ymm3) to scalar in xmm1
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $0, %ymm3, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1       # total_b = vec_sum + scalar_tail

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
    movq    %r12, %rax
    imulq   $8, %rax
    addq    %rax, %r10                # A_base += step (r10 now points to next row's A[0])
    addq    %rax, %r11                # B_base += step

    # Increment i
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
