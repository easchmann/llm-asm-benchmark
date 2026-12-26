    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Stack is still 16-byte aligned (6 pushes = 48 bytes, 48 % 16 == 0)

    # Arguments:
    # rdi: m
    # rsi: n
    # rdx: A
    # rcx: s
    # r8:  q
    # r9:  p
    # [rsp+8+6*8] = [rsp+56]: r_vec

    movq 56(%rsp), %r15    # r15 = r_vec
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %rbx        # rbx = s
    # r8 = q, r9 = p

    # Zero out s[0..m-1]
    xorq %rax, %rax
    testq %r12, %r12
    jle .Ls_zero_done
.Ls_zero_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%rbx, %rax, 8)
    addq $2, %rax
    cmpq %rax, %r12
    jb .Ls_zero_loop
.Ls_zero_done:

    # s = A^T r
    # For i = 0 to n-1:
    #   ri = r_vec[i]
    #   For j = 0 to m-1:
    #     s[j] += A[i*m + j] * ri

    xorq %rax, %rax        # i = 0
    testq %r13, %r13
    jle .Ls_done
.Ls_outer:
    # Load r_vec[i]
    vmovsd (%r15, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Compute row pointer: A + i*m*8
    movq %rax, %rcx
    imulq %r12, %rcx, %rcx
    leaq (%r14, %rcx, 8), %rcx   # rcx = &A[i*m]

    # Vectorized inner loop: process 4 doubles at a time
    movq %r12, %rdx
    shrq $2, %rdx              # rdx = m/4
    xorq %r11, %r11            # j_idx = 0 (in units of 4)

    testq %rdx, %rdx
    jle .Ls_rem

.Ls_inner:
    vmovupd (%rcx, %r11, 4), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rbx, %r11, 4), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx, %r11, 4)
    incq %r11
    cmpq %r11, %rdx
    jb .Ls_inner

    # Remainder: m%4 elements
.Ls_rem:
    # Start index = (m/4)*4
    movq %r12, %rdx
    andq $3, %rdx              # rdx = m%4
    movq %r12, %r13
    subq %rdx, %r13            # r13 = m - m%4 = start index
    # Loop over remainder
    testq %rdx, %rdx
    jle .Ls_next_outer

    movq %r13, %r11            # r11 = current index
.Ls_rem_scalar:
    vmulsd (%rcx, %r11, 8), %xmm1
    vaddsd (%rbx, %r11, 8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbx, %r11, 8)
    incq %r11
    cmpq %r11, %r12
    jb .Ls_rem_scalar
    jmp .Ls_next_outer

.Ls_next_outer:
    incq %rax
    cmpq %rax, %r13
    jb .Ls_outer
.Ls_done:

    # q = A p
    # For i = 0 to n-1:
    #   acc = 0
    #   For j = 0 to m-1:
    #     acc += A[i*m + j] * p[j]
    #   q[i] = acc

    xorq %rax, %rax            # i = 0
    testq %r13, %r13
    jle .Lq_done
.Lq_outer:
    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # Row pointer: A + i*m*8
    movq %rax, %rcx
    imulq %r12, %rcx, %rcx
    leaq (%r14, %rcx, 8), %rcx   # rcx = &A[i*m]

    # Vectorized inner loop: process 4 doubles at a time
    movq %r12, %rdx
    shrq $2, %rdx              # rdx = m/4
    xorq %r11, %r11            # j_idx = 0

    testq %rdx, %rdx
    jle .Lq_rem

.Lq_inner:
    vmovupd (%rcx, %r11, 4), %ymm2
    vmovupd (%r9, %r11, 4), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm0
    incq %r11
    cmpq %r11, %rdx
    jb .Lq_inner

    # Remainder: m%4 elements
.Lq_rem:
    movq %r12, %rdx
    andq $3, %rdx              # rdx = m%4
    movq %r12, %r13
    subq %rdx, %r13            # r13 = start index
    testq %rdx, %rdx
    jle .Lq_reduce

    movq %r13, %r11
.Lq_rem_scalar:
    vmulsd (%rcx, %r11, 8), %xmm2
    vmulsd (%r9, %r11, 8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %r11
    cmpq %r11, %r12
    jb .Lq_rem_scalar

.Lq_reduce:
    # Horizontal sum of ymm0
    # Move upper 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has [acc0+acc2, acc1+acc3]
    vshufpd $1, %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm0, %xmm0
    # Store to q[i]
    vmovsd %xmm0, (%r8, %rax, 8)

    incq %rax
    cmpq %rax, %r13
    jb .Lq_outer
.Lq_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
