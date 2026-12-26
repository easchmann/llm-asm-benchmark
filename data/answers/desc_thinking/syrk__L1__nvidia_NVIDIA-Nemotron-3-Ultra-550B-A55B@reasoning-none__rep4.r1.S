.text
.global syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI)
    # RDI = n (long)
    # RSI = m (long)
    # XMM0 = alpha (double)
    # XMM1 = beta (double)
    # RDX = C (double*)
    # RCX = A (double*)

    movq %rdi, %r15        # r15 = n
    movq %rsi, %r14        # r14 = m
    movq %rdx, %r13        # r13 = C (base pointer)
    movq %rcx, %r12        # r12 = A (base pointer)

    # Broadcast alpha and beta to XMM registers for scalar ops
    vmovsd %xmm0, %xmm14   # xmm14 = alpha
    vmovsd %xmm1, %xmm15   # xmm15 = beta
    # Also broadcast to YMM for vector ops
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

    xorq %rax, %rax       # i = 0

.L_outer_loop:
    cmpq %r15, %rax
    jge .L_outer_done

    # Compute row_i_A = A + i * m
    movq %rax, %rdi
    imulq %r14, %rdi      # rdi = i * m
    addq %r12, %rdi       # rdi = A + i*m (row i of A)

    # Compute row_i_C = C + i * n
    movq %rax, %rdi
    imulq %r15, %rdi      # rdi = i * n
    addq %r13, %rdi       # rdi = C + i*n (row i of C)
    movq %rdi, %rbp       # rbp = row_i_C (save for later use)

    xorq %rbx, %rbx       # j = 0

.L_inner_loop:
    cmpq %rax, %rbx
    jg .L_inner_done

    # Compute row_j_A = A + j * m
    movq %rbx, %rdi
    imulq %r14, %rdi      # rdi = j * m
    addq %r12, %rdi       # rdi = A + j*m (row j of A)
    movq %rdi, %r10       # r10 = row_j_A

    # Initialize sum = 0
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

    movq $0, %rcx         # k = 0

.L_vec_loop:
    # Check if 4 elements can be processed
    leaq 4(%rcx), %rdi
    cmpq %r14, %rdi
    jg .L_vec_done

    # Load A[i][k..k+3] and A[j][k..k+3]
    vmovupd (%rdi,%rcx,8), %ymm6      # A[i] + k
    vmovupd (%r10,%rcx,8), %ymm7      # A[j] + k

    # Multiply: ymm6 *= ymm7
    vmulpd %ymm7, %ymm6, %ymm6

    # Accumulate into ymm2
    vaddpd %ymm6, %ymm2, %ymm2

    # Next iteration
    leaq 4(%rcx), %rcx
    jmp .L_vec_loop

.L_vec_done:
    # Horizontal sum of ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    # Scalar remainder loop
    movq %rcx, %rdi
.L_scalar_loop:
    cmpq %r14, %rdi
    jge .L_scalar_done

    vmovsd (%rdi,%rdi,8), %xmm3       # A[i][k]
    vmovsd (%r10,%rdi,8), %xmm4       # A[j][k]
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rdi
    jmp .L_scalar_loop

.L_scalar_done:
    # sum is in xmm2
    # Load C[i][j]
    movq %rbp, %rdi
    addq %rbx, %rdi           # C + i*n + j
    vmovsd (%rdi), %xmm3      # C[i][j]

    # Compute beta * C[i][j] + alpha * sum
    vmulsd %xmm15, %xmm3, %xmm3    # beta * C
    vmulsd %xmm14, %xmm2, %xmm2    # alpha * sum
    vaddsd %xmm2, %xmm3, %xmm3    # result
    vmovsd %xmm3, (%rdi)          # store back

    incq %rbx
    jmp .L_inner_loop

.L_inner_done:
    incq %rax
    jmp .L_outer_loop

.L_outer_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
