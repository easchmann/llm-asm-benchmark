.text
.globl atax
.type atax, @function
.p2align 4
atax:
    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # Save the original A pointer for the second pass.
    pushq %rdx

    # rax = n rounded down to a multiple of four.
    movq %rsi, %rax
    andq $-4, %rax

    # First pass: tmp[i] = dot(A[i, :], x).
    xorl %r10d, %r10d                 # i = 0
.Ltmp_row_loop:
    cmpq %rdi, %r10
    jge .Ltmp_done

    xorl %r11d, %r11d                 # j = 0
    vxorpd %ymm0, %ymm0, %ymm0        # four partial sums

.Ltmp_vector_loop:
    cmpq %rax, %r11
    jge .Ltmp_vector_done

    vmovupd (%rdx,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r11
    jmp .Ltmp_vector_loop

.Ltmp_vector_done:
    # Reduce ymm0 to one scalar in the low element of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Ltmp_scalar_loop:
    cmpq %rsi, %r11
    jge .Ltmp_store

    vmovsd (%rdx,%r11,8), %xmm1
    vmovsd (%rcx,%r11,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Ltmp_scalar_loop

.Ltmp_store:
    vmovsd %xmm0, (%r9,%r10,8)
    leaq (%rdx,%rsi,8), %rdx           # Advance to the next row of A.
    incq %r10
    jmp .Ltmp_row_loop

.Ltmp_done:
    popq %rdx                           # Restore A to its first row.

    # y has undefined initial contents, so initialize all of it to zero.
    xorl %r11d, %r11d
    vxorpd %ymm0, %ymm0, %ymm0

.Ly_zero_vector_loop:
    cmpq %rax, %r11
    jge .Ly_zero_scalar_loop

    vmovupd %ymm0, (%r8,%r11,8)
    addq $4, %r11
    jmp .Ly_zero_vector_loop

.Ly_zero_scalar_loop:
    cmpq %rsi, %r11
    jge .Ly_zero_done

    vmovsd %xmm0, (%r8,%r11,8)
    incq %r11
    jmp .Ly_zero_scalar_loop

.Ly_zero_done:
    # Second pass: y[j] += tmp[i] * A[i,j], accumulating by rows.
    xorl %r10d, %r10d                 # i = 0

.Ly_row_loop:
    cmpq %rdi, %r10
    jge .Ly_done

    vbroadcastsd (%r9,%r10,8), %ymm0
    xorl %r11d, %r11d                 # j = 0

.Ly_vector_loop:
    cmpq %rax, %r11
    jge .Ly_scalar_loop

    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%r11,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)

    addq $4, %r11
    jmp .Ly_vector_loop

.Ly_scalar_loop:
    cmpq %rsi, %r11
    jge .Ly_next_row

    vmovsd (%rdx,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r8,%r11,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r11,8)

    incq %r11
    jmp .Ly_scalar_loop

.Ly_next_row:
    leaq (%rdx,%rsi,8), %rdx
    incq %r10
    jmp .Ly_row_loop

.Ly_done:
    vzeroupper
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
