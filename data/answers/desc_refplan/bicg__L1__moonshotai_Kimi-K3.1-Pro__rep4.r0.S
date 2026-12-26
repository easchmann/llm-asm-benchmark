    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Load the seventh argument, r, from the stack.
    movq 8(%rsp), %r10

    # r11 = m rounded down to a multiple of four.
    movq %rdi, %r11
    andq $-4, %r11

    # Clear s[0..m-1].
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax

.Lclear_s_vector:
    cmpq %r11, %rax
    jae .Lclear_s_scalar
    vmovups %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lclear_s_vector

.Lclear_s_scalar:
    cmpq %rdi, %rax
    jae .Lrow_start
    vmovsd %xmm0, (%rcx,%rax,8)
    incq %rax
    jmp .Lclear_s_scalar

.Lrow_start:
    # ymm2 accumulates the dot product; ymm3 contains r[i] in all lanes.
    vxorpd %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r10), %ymm3
    xorl %eax, %eax

.Lrow_vector:
    cmpq %r11, %rax
    jae .Lreduce_dot

    # Load four elements of the current row.
    vmovups (%rdx,%rax,8), %ymm4

    # Accumulate A[i][j] * p[j] into the dot-product accumulator.
    vmulpd (%r9,%rax,8), %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # s[j] += A[i][j] * r[i].
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd (%rcx,%rax,8), %ymm5, %ymm5
    vmovups %ymm5, (%rcx,%rax,8)

    addq $4, %rax
    jmp .Lrow_vector

.Lreduce_dot:
    # Reduce the four double-precision lanes of ymm2 to one scalar.
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2

.Lrow_scalar:
    cmpq %rdi, %rax
    jae .Lstore_q

    vmovsd (%rdx,%rax,8), %xmm4

    # Add the scalar tail to the dot product.
    vmulsd (%r9,%rax,8), %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    # Update the scalar tail of s.
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rax,8)

    incq %rax
    jmp .Lrow_scalar

.Lstore_q:
    vmovsd %xmm2, (%r8)

    # Advance to the next row and the next q/r elements.
    leaq (%rdx,%rdi,8), %rdx
    addq $8, %r10
    addq $8, %r8
    decq %rsi
    jnz .Lrow_start

    vzeroupper
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
