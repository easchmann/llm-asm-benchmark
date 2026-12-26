    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          # r10 = n

    # Outer loop counter
    xorl    %r11d, %r11d        # i = 0

outer_loop:
    cmpq    %r10, %r11
    jge     done

    # Compute row offset: i * n
    movq    %r11, %rax
    imulq   %r10, %rax
    shlq    $3, %rax            # multiply by 8 (sizeof double)

    # Row addresses
    leaq    (%rsi,%rax), %r12   # A row
    leaq    (%rdx,%rax), %r13   # B row

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2  # sumA = 0
    vxorpd  %ymm3, %ymm3, %ymm3  # sumB = 0
    xorl    %eax, %eax           # j = 0

inner_loop:
    cmpq    %r10, %rax
    jge     inner_done

    # Try to process 4 elements at a time
    leaq    4(%rax), %rbx
    cmpq    %r10, %rbx
    jg      scalar_inner

    # Load 4 doubles from A, x
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # Load 4 doubles from B, x
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $4, %rax
    jmp     inner_loop

scalar_inner:
    # Scalar path for remaining elements
    movsd   (%r12,%rax,8), %xmm4
    movsd   (%r8,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r13,%rax,8), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rax
    jmp     inner_loop

inner_done:
    # Horizontal sum for A (ymm2)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovddup %xmm2, %xmm2

    # Horizontal sum for B (ymm3)
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovddup %xmm3, %xmm3

    # Store tmp[i] = sumA
    movsd   %xmm2, (%rcx,%r11,8)

    # y[i] = alpha * sumA + beta * sumB
    vmovsd  %xmm0, %xmm4, %xmm4   # alpha
    vmulsd  %xmm2, %xmm4, %xmm2
    vmovsd  %xmm1, %xmm4, %xmm4   # beta
    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    movsd   %xmm2, (%r9,%r11,8)

    incq    %r11
    jmp     outer_loop

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gesummv, .-gesummv
