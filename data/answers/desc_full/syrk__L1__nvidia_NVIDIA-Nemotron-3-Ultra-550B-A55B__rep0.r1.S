.text
.globl syrk
.type syrk, @function
.align 16
syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64):
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq %rdi, %r14        # n
    movq %rsi, %r15        # m
    movq %rdx, %r12        # C
    movq %rcx, %r13        # A

    # Save alpha, beta in XMM registers
    vmovsd %xmm0, %xmm5    # alpha
    vmovsd %xmm1, %xmm6    # beta

    # Compute row strides: C_stride = n * 8, A_stride = m * 8
    movq %r14, %rax
    shlq $3, %rax          # n * 8
    movq %rax, %rdi        # rdi = C_stride
    movq %r15, %rax
    shlq $3, %rax          # m * 8
    movq %rax, %rsi        # rsi = A_stride

    # Outer loop over i (0 .. n-1)
    xorq %rbx, %rbx        # i = 0
.loop_i:
    cmpq %r14, %rbx
    jge .end_i

    # C_i = C + i * C_stride
    movq %rbx, %rax
    imulq %rdi, %rax
    addq %r12, %rax        # rax = &C[i][0]

    # A_i = A + i * A_stride
    movq %rbx, %rcx
    imulq %rsi, %rcx
    addq %r13, %rcx        # rcx = &A[i][0]

    # Inner loop over j (0 .. i)
    xorq %rbp, %rbp        # j = 0
.loop_j:
    cmpq %rbx, %rbp
    jg .end_j

    # Address of C[i][j]
    leaq (%rax,%rbp,8), %rdx

    # Address of A_j = A + j * A_stride
    movq %rbp, %r8
    imulq %rsi, %r8
    addq %r13, %r8         # r8 = &A[j][0]

    # Dot product of A_i (rcx) and A_j (r8) of length m (r15)
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    xorq %r9, %r9                # k = 0

    # Vectorized loop (4 doubles per iteration)
    movq %r15, %r10
    subq $4, %r10
    jl .horizontal_sum        # if m < 4, skip vector loop
.vector_loop:
    vmovupd (%rcx,%r9,8), %ymm1
    vmovupd (%r8,%r9,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1   # ymm1 = A_i[k:k+4] * A_j[k:k+4]
    vaddpd %ymm0, %ymm1, %ymm0   # accumulate
    addq $4, %r9
    cmpq %r10, %r9
    jle .vector_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (4 doubles) into xmm4
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm0, %xmm4, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm4            # xmm4 = sum of vector part

    # Scalar remainder loop
    cmpq %r15, %r9
    jge .dot_done
.scalar_loop:
    movsd (%rcx,%r9,8), %xmm3
    mulsd (%r8,%r9,8), %xmm3
    addsd %xmm3, %xmm4
    incq %r9
    cmpq %r15, %r9
    jl .scalar_loop

.dot_done:
    # Update C[i][j] = beta * C[i][j] + alpha * dot
    movsd (%rdx), %xmm0        # load C[i][j]
    mulsd %xmm6, %xmm0         # beta * C
    mulsd %xmm5, %xmm4         # alpha * dot
    addsd %xmm4, %xmm0
    movsd %xmm0, (%rdx)        # store

    # Next j
    incq %rbp
    jmp .loop_j

.end_j:
    # Next i
    incq %rbx
    jmp .loop_i

.end_i:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size syrk, .-syrk
