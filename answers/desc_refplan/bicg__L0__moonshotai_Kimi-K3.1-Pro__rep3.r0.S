        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        # Load the seventh argument, r, from the stack.
        movq    8(%rsp), %r10

        # r11 = m rounded down to a multiple of four.
        movq    %rdi, %r11
        andq    $-4, %r11

        # Clear s[0..m-1].
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lclear_s_vector:
        cmpq    %r11, %rax
        jge     .Lclear_s_tail
        vmovups %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclear_s_vector

.Lclear_s_tail:
        cmpq    %rdi, %rax
        jge     .Lclear_s_done
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lclear_s_tail

.Lclear_s_done:
        testq   %rsi, %rsi
        jle     .Lreturn

        # Each iteration processes one row of A.
.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2       # q dot-product accumulator
        vbroadcastsd (%r10), %ymm3        # r[i] in all four lanes
        xorl    %eax, %eax                # j = 0

.Lrow_vector:
        cmpq    %r11, %rax
        jge     .Lreduce_q

        vmovups (%rdx,%rax,8), %ymm4      # A[i][j..j+3]
        vmovups (%r9,%rax,8), %ymm5       # p[j..j+3]

        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmulpd  %ymm3, %ymm4, %ymm4       # A[i][j..j+3] * r[i]
        vmovups (%rcx,%rax,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovups %ymm4, (%rcx,%rax,8)

        addq    $4, %rax
        jmp     .Lrow_vector

.Lreduce_q:
        # Reduce the four q partial sums to the scalar in xmm2.
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

.Lrow_scalar:
        cmpq    %rdi, %rax
        jge     .Lstore_q

        vmovsd  (%rdx,%rax,8), %xmm4      # A[i][j]
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2

        vmulsd  %xmm3, %xmm4, %xmm4       # A[i][j] * r[i]
        vmovsd  (%rcx,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)

        incq    %rax
        jmp     .Lrow_scalar

.Lstore_q:
        vmovsd  %xmm2, (%r8)

        # Advance to the next row.
        leaq    (%rdx,%rdi,8), %rdx
        addq    $8, %r10
        addq    $8, %r8
        decq    %rsi
        jne     .Lrow_loop

.Lreturn:
        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
