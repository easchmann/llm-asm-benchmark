    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters
    movq   %rdi, %r10          # n
    movapd %xmm0, %xmm8        # alpha
    movapd %xmm1, %xmm9        # beta
    movq   %rcx, %rbx          # A
    movq   %r8,  %r12          # B
    movq   16(%rbp), %r11      # x
    movq   24(%rbp), %rsi      # y

    xorl   %r13d, %r13d        # i = 0

.Louter_loop:
    # Compute vector loop limit: n & ~3
    movq   %r10, %r15
    andq   $-4, %r15

    # Initialize vector accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    xorl   %r14d, %r14d        # j = 0
    testq  %r15, %r15
    jz     .Lskip_vec

.Lvec_loop:
    cmpq   %r15, %r14
    jge    .Lvec_done
    vmovupd (%rbx,%r14,8), %ymm2
    vmovupd (%r12,%r14,8), %ymm3
    vmovupd (%r11,%r14,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1
    addq    $4, %r14
    jmp     .Lvec_loop

.Lvec_done:
    # Horizontal sum of ymm0 -> xmm10
    vperm2f128 $1, %ymm0, %ymm0, %ymm2
    vaddpd     %ymm2, %ymm0, %ymm0
    vunpckhpd  %ymm0, %ymm0, %ymm3
    vaddpd     %ymm3, %ymm0, %ymm0
    vmovsd     %xmm0, %xmm10

    # Horizontal sum of ymm1 -> xmm11
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd     %ymm2, %ymm1, %ymm1
    vunpckhpd  %ymm1, %ymm1, %ymm3
    vaddpd     %ymm3, %ymm1, %ymm1
    vmovsd     %xmm1, %xmm11
    jmp        .Ltail_start

.Lskip_vec:
    vxorpd %xmm10, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11

.Ltail_start:
    # Remaining elements (0..3)
    cmpq   %r10, %r14
    jge    .Ltail_done

.Ltail_loop:
    movsd  (%rbx,%r14,8), %xmm2
    movsd  (%r12,%r14,8), %xmm3
    movsd  (%r11,%r14,8), %xmm4
    mulsd  %xmm4, %xmm2
    mulsd  %xmm4, %xmm3
    addsd  %xmm2, %xmm10
    addsd  %xmm3, %xmm11
    incq   %r14
    cmpq   %r10, %r14
    jl     .Ltail_loop

.Ltail_done:
    # y[i] = alpha * dotA + beta * dotB
    movsd  %xmm10, %xmm0
    mulsd  %xmm8, %xmm0
    movsd  %xmm11, %xmm1
    mulsd  %xmm9, %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%rsi,%r13,8)

    # Advance A and B pointers by n*8 bytes
    movq   %r10, %rax
    shlq   $3, %rax
    addq   %rax, %rbx
    addq   %rax, %r12

    incq   %r13
    cmpq   %r10, %r13
    jl     .Louter_loop

    # Epilogue
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
