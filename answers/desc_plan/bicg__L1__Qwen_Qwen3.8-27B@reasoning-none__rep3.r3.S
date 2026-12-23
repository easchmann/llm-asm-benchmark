    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load 7th argument (r) from stack
    # Stack layout after prologue:
    # rbp -> saved rbp
    # rbp+8 -> return address
    # rbp+16 -> 7th argument (r)
    movq    16(%rbp), %r10   # r10 = r

    # Save arguments to callee-saved registers
    movq    %rdi, %r13       # r13 = m
    movq    %rsi, %r14       # r14 = n
    movq    %rdx, %r12       # r12 = A
    movq    %rcx, %rbx       # rbx = s
    movq    %r8,  %r15       # r15 = q
    # r9 = p (use directly)

    # Zero s array (m elements)
    movq    %r13, %rax
    shrq    $2, %rax         # m/4
    testq   %rax, %rax
    jz      .Lzero_vec_done

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rcx       # rcx = s pointer
    .Lzero_vec:
        vmovapd %ymm0, (%rcx)
        addq    $32, %rcx
        decq    %rax
        jne     .Lzero_vec
    .Lzero_vec_done:

    # Zero remaining elements of s (m % 4 elements)
    movq    %r13, %rax
    andq    $3, %rax         # m % 4
    testq   %rax, %rax
    jz      .Lzero_tail_done

    movq    %r13, %r11
    andq    $-4, %r11
    salq    $3, %r11
    leaq    (%rbx, %r11), %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
    .Lzero_tail:
        movsd   %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .Lzero_tail
    .Lzero_tail_done:

    # Outer loop: i from 0 to n-1
    xorq    %rax, %rax       # i = 0

    .Louter_loop:
        cmpq    %r14, %rax   # i < n?
        jge     .Louter_loop_done

        # Load r[i] and broadcast to ymm0
        leaq    (%r10, %rax, 8), %rcx
        movsd   (%rcx), %xmm0
        vbroadcastsd %xmm0, %ymm0

        # Initialize accumulators
        vxorpd  %ymm1, %ymm1, %ymm1  # vector accumulator for dot product
        vxorpd  %xmm5, %xmm5, %xmm5  # scalar accumulator for tail dot product

        # Compute A row pointer: A + i * m * 8
        movq    %r13, %r11
        imulq   %rax, %r11
        salq    $3, %r11
        leaq    (%r12, %r11), %rsi   # rsi = A_row_ptr

        movq    %r9,  %rcx           # rcx = p
        movq    %rbx, %rdx           # rdx = s

        # Vectorized inner loop: process 4 doubles at a time
        movq    %r13, %r11
        shrq    $2, %r11             # m/4
        testq   %r11, %r11
        jz      .Lvec_done

        .Lvec_inner:
            vmovapd (%rsi), %ymm2
            vmovapd (%rcx), %ymm3

            # dot product: A * p
            vmulpd  %ymm3, %ymm2, %ymm2
            vaddpd  %ymm2, %ymm1, %ymm1

            # s update: r_i * A
            vmulpd  %ymm0, %ymm2, %ymm2
            vmovapd (%rdx), %ymm4
            vaddpd  %ymm2, %ymm4, %ymm4
            vmovapd %ymm4, (%rdx)

            addq    $32, %rsi
            addq    $32, %rcx
            addq    $32, %rdx
            decq    %r11
            jne     .Lvec_inner
        .Lvec_done:

        # Scalar tail inner loop
        movq    %r13, %r11
        andq    $3, %r11             # m % 4
        testq   %r11, %r11
        jz      .Ltail_done

        .Ltail_inner:
            movsd   (%rsi), %xmm2    # a = A[i][j]
            movsd   (%rcx), %xmm3    # p_j = p[j]
            mulsd   %xmm3, %xmm2     # a * p_j
            addsd   %xmm2, %xmm5     # tail_acc += a * p_j

            mulsd   %xmm0, %xmm2     # r_i * a
            movsd   (%rdx), %xmm4    # s_j
            addsd   %xmm2, %xmm4     # s_j += r_i * a
            movsd   %xmm4, (%rdx)    # store s_j

            addq    $8, %rsi
            addq    $8, %rcx
            addq    $8, %rdx
            decq    %r11
            jne     .Ltail_inner
        .Ltail_done:

        # Reduce vector accumulator ymm1 to scalar
        vextractf128 $1, %ymm1, %xmm6
        vaddpd       %xmm6, %xmm1, %xmm1
        movhlps      %xmm1, %xmm6
        addsd        %xmm6, %xmm1

        # Add tail accumulator
        addsd        %xmm5, %xmm1

        # Store q[i]
        leaq    (%r15, %rax, 8), %rcx
        movsd   %xmm1, (%rcx)

        incq    %rax
        jmp     .Louter_loop
    .Louter_loop_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
