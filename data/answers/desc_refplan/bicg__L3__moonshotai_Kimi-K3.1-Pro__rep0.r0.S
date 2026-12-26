        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # Load the seventh argument, r, from the stack.
        movq    8(%rsp), %r10

        # r11 = m rounded down to a multiple of four.
        movq    %rdi, %r11
        andq    $-4, %r11

        # Clear s[0..m-1].
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
.Lclear_s_vector:
        cmpq    %r11, %rax
        jae     .Lclear_s_scalar
        vmovups %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lclear_s_vector

.Lclear_s_scalar:
        cmpq    %rdi, %rax
        jae     .Lrow_loop
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lclear_s_scalar

.Lrow_loop:
        # ymm2 accumulates A[i][:] * p; ymm3 holds r[i] in every lane.
        vxorpd      %ymm2, %ymm2, %ymm2
        vbroadcastsd (%r10), %ymm3
        xorl        %eax, %eax

.Lcolumn_vector:
        cmpq    %r11, %rax
        jae     .Lreduce_dot

        vmovups (%rdx,%rax,8), %ymm4       # Four elements of A.
        vmovups (%r9,%rax,8), %ymm5        # Four elements of p.
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        # s[j..j+3] += A[i][j..j+3] * r[i].
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovups (%rcx,%rax,8), %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovups %ymm4, (%rcx,%rax,8)

        addq    $4, %rax
        jmp     .Lcolumn_vector

.Lreduce_dot:
        # Reduce the four double-precision lanes of ymm2 to xmm0[0].
        vextractf128 $1, %ymm2, %xmm1
        vaddpd      %xmm1, %xmm2, %xmm2
        vpermilpd   $1, %xmm2, %xmm1
        vaddsd      %xmm1, %xmm2, %xmm0

.Lcolumn_scalar:
        cmpq    %rdi, %rax
        jae     .Lstore_q

        vmovsd  (%rdx,%rax,8), %xmm1       # A[i][j]
        vmulsd  (%r9,%rax,8), %xmm1, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        # s[j] += A[i][j] * r[i].
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%rax,8)

        incq    %rax
        jmp     .Lcolumn_scalar

.Lstore_q:
        vmovsd  %xmm0, (%r8)

        # Advance to the next matrix row and corresponding r/q elements.
        leaq    (%rdx,%rdi,8), %rdx
        addq    $8, %r10
        addq    $8, %r8
        decq    %rsi
        jne     .Lrow_loop

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
