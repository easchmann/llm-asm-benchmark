        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # Arguments:
        #   rdi = m, rsi = n, rdx = A, rcx = s
        #   r8 = q, r9 = p, 8(%rsp) = r
        movq    8(%rsp), %r10

        # Number of elements handled by each four-wide vector iteration.
        movq    %rdi, %r11
        andq    $-4, %r11

        # Initialize s[0..m-1] to zero.
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax

        .p2align 4
.Lzero_vectors:
        cmpq    %r11, %rax
        jge     .Lzero_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vectors

.Lzero_tail:
        cmpq    %rdi, %rax
        jge     .Lrow_loop
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

        .p2align 4
.Lrow_loop:
        # Broadcast r[i] and start a new accumulation for q[i].
        vbroadcastsd (%r10), %ymm1
        vxorpd  %ymm5, %ymm5, %ymm5
        xorl    %eax, %eax

        .p2align 4
.Linner_vectors:
        cmpq    %r11, %rax
        jge     .Lreduce_q

        # Load four A and p elements.
        vmovupd (%rdx,%rax,8), %ymm2
        vmovupd (%r9,%rax,8), %ymm3

        # s[j:j+4] += r[i] * A[i][j:j+4]
        vmulpd  %ymm1, %ymm2, %ymm4
        vmovupd (%rcx,%rax,8), %ymm6
        vaddpd  %ymm4, %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)

        # Accumulate four independent partial sums for q[i].
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5

        addq    $4, %rax
        jmp     .Linner_vectors

.Lreduce_q:
        # Reduce the four q partial sums to a scalar in xmm5.
        vextractf128 $1, %ymm5, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5

        cmpq    %rdi, %rax
        jge     .Lstore_q

        .p2align 4
.Linner_tail:
        vmovsd  (%rdx,%rax,8), %xmm2

        # s[j] += r[i] * A[i][j]
        vmulsd  %xmm1, %xmm2, %xmm3
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)

        # q[i] += A[i][j] * p[j]
        vmulsd  (%r9,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5

        incq    %rax
        cmpq    %rdi, %rax
        jl      .Linner_tail

.Lstore_q:
        vmovsd  %xmm5, (%r8)

        # Advance q, r, and A to the next row.
        addq    $8, %r8
        addq    $8, %r10
        leaq    (%rdx,%rdi,8), %rdx

        decq    %rsi
        jne     .Lrow_loop

        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
