        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # The seventh argument, r, is passed on the stack.
        movq    8(%rsp), %r10

        # Initialize s[0..m-1] to zero.
        xorl    %r11d, %r11d              # j = 0
        movq    %rdi, %rax
        andq    $-4, %rax                 # V = m - (m % 4)
        vxorpd  %ymm0, %ymm0, %ymm0

.Lzero_vector:
        cmpq    %rax, %r11
        jae     .Lzero_tail
        vmovupd %ymm0, (%rcx,%r11,8)
        addq    $4, %r11
        jmp     .Lzero_vector

.Lzero_tail:
        cmpq    %rdi, %r11
        jae     .Louter_loop
        vmovsd  %xmm0, (%rcx,%r11,8)
        incq    %r11
        jmp     .Lzero_tail

.Louter_loop:
        xorl    %r11d, %r11d              # j = 0
        movq    %rdi, %rax
        andq    $-4, %rax                 # V = m - (m % 4)
        vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator for q[i]
        vbroadcastsd (%r10), %ymm1        # four copies of r[i]

.Linner_vector:
        cmpq    %rax, %r11
        jae     .Lreduce_q

        vmovupd (%rdx,%r11,8), %ymm2      # A[i,j..j+3]
        vmovupd (%r9,%r11,8), %ymm3       # p[j..j+3]
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        vmovupd (%rcx,%r11,8), %ymm4      # s[j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2       # r[i] * A[i,j..j+3]
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r11,8)

        addq    $4, %r11
        jmp     .Linner_vector

.Lreduce_q:
        # Sum the four q accumulator lanes into XMM0's low lane.
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

.Linner_tail:
        cmpq    %rdi, %r11
        jae     .Lrow_done

        vmovsd  (%rdx,%r11,8), %xmm2      # A[i,j]
        vmulsd  %xmm1, %xmm2, %xmm3       # r[i] * A[i,j]
        vmovsd  (%rcx,%r11,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%r11,8)

        vmulsd  (%r9,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        incq    %r11
        jmp     .Linner_tail

.Lrow_done:
        vmovsd  %xmm0, (%r8)              # q[i]

        movq    %rdi, %rax
        shlq    $3, %rax
        addq    %rax, %rdx                # advance A by one row (8*m bytes)
        addq    $8, %r8                   # advance to q[i+1]
        addq    $8, %r10                  # advance to r[i+1]
        decq    %rsi
        jnz     .Louter_loop

        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
