    .text
    .globl atax
    .type atax, @function

atax:
    # System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # x
    movq %r8, %rbx         # y
    movq %r9, %rbp         # tmp

    # Clear y: first 4 at a time
    movq %r13, %r10
    andq $-4, %r10         # r10 = n & -4 (multiple of 4)
    xorl %ecx, %ecx
clear_y_loop:
    cmpq %r10, %rcx
    jge clear_y_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp clear_y_loop
clear_y_scalar:
    cmpq %r13, %rcx
    jge clear_y_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp clear_y_scalar
clear_y_done:

    # Outer loop over rows
    movq %r14, %rdx        # rdx = current row pointer = A
    xorl %eax, %eax        # row counter
row_loop:
    cmpq %r12, %rax
    jge done

    # Compute dot product: tmp[i] = sum_j A[i][j] * x[j]
    xorl %ecx, %ecx        # j = 0
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator
    movq %r13, %r11
    andq $-4, %r11         # vector end
dot_vec_loop:
    cmpq %r11, %rcx
    jge dot_vec_done
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp dot_vec_loop
dot_vec_done:
    # Horizontal add the 4 lanes of ymm0 to get scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Now xmm0[0] = partial sum from vector part

    # Scalar tail
dot_scalar_loop:
    cmpq %r13, %rcx
    jge dot_done
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd (%r15,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp dot_scalar_loop
dot_done:
    vmovsd %xmm0, (%rbp,%rax,8)   # tmp[i] = sum

    # Update y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%rbp,%rax,8), %ymm3   # broadcast s = tmp[i]
    xorl %ecx, %ecx
    movq %r13, %r11
    andq $-4, %r11
y_vec_loop:
    cmpq %r11, %rcx
    jge y_scalar_loop
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%rbx,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    addq $4, %rcx
    jmp y_vec_loop
y_scalar_loop:
    cmpq %r13, %rcx
    jge y_done
    vmovsd (%rdx,%rcx,8), %xmm4
    vmovsd (%rbp,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vmovsd (%rbx,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm4
    vmovsd %xmm4, (%rbx,%rcx,8)
    incq %rcx
    jmp y_scalar_loop
y_done:

    # Advance row pointer by 8*n
    leaq (%rdx,%r13,8), %rdx
    incq %rax
    jmp row_loop

done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size atax, .-atax
