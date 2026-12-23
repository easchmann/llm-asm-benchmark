    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A base
    movq %rcx, %r14          # s base
    movq %r8, %r15           # q base
    movq %r9, %rax           # p base
    movq 16(%rbp), %rdx      # r base (on stack)

    # Save p and r in registers we can use later
    movq %rax, %r9           # p
    movq %rdx, %r8           # r

    # ============ Compute s = A^T * r ============
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], j=0..m-1
    xorq %r10, %r10          # j = 0
.L_s_outer:
    cmpq %rbx, %r10          # j < m?
    jge .L_s_done

    # Initialize accumulator to 0.0
    vxorpd %xmm7, %xmm7, %xmm7

    # A pointer for row-major: base + j*8
    movq %r13, %rax          # A base
    imulq $8, %r10, %rcx
    addq %rcx, %rax          # A + j*8
    movq %r8, %rdx           # r base
    xorq %r11, %r11          # i = 0

.L_s_inner:
    cmpq %r12, %r11          # i < n?
    jge .L_s_inner_done

    vmovsd (%rax), %xmm0     # A[i*m + j]
    vmulsd (%rdx), %xmm0, %xmm0  # * r[i]
    vaddsd %xmm0, %xmm7, %xmm7   # sum +=

    # Move to next row: A += m*8
    movq %rbx, %rcx
    shlq $3, %rcx            # m*8
    addq %rcx, %rax
    addq $8, %rdx            # r[i+1]
    incq %r11
    jmp .L_s_inner

.L_s_inner_done:
    # Store s[j]
    movq %r14, %rax
    imulq $8, %r10, %rcx
    addq %rcx, %rax
    vmovsd %xmm7, (%rax)

    incq %r10
    jmp .L_s_outer

.L_s_done:

    # ============ Compute q = A * p ============
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], i=0..n-1
    xorq %r10, %r10          # i = 0
.L_q_outer:
    cmpq %r12, %r10          # i < n?
    jge .L_q_done

    # Row pointer: A + i*m*8
    movq %r13, %rax          # A base
    movq %rbx, %rcx
    imulq %r10, %rcx         # i*m
    shlq $3, %rcx            # *8
    addq %rcx, %rax          # row_start

    movq %r9, %rdx           # p base

    # Vector accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # Vector loop: process 4 doubles at a time if m >= 4
    movq %rbx, %rcx
    andq $-4, %rcx           # m rounded down to multiple of 4
    xorq %r11, %r11          # j = 0

.L_q_vec_loop:
    cmpq %rcx, %r11          # j < vec_end?
    jge .L_q_vec_done

    vmovupd (%rax), %ymm0    # A[i*m + j..j+3]
    vmovupd (%rdx), %ymm1    # p[j..j+3]
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    addq $32, %rax
    addq $32, %rdx
    addq $4, %r11
    jmp .L_q_vec_loop

.L_q_vec_done:
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $0b01, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    # Now xmm2[0] has the scalar sum from vector part

    # Scalar remainder - start accumulator from xmm2[0]
    vmovapd %xmm2, %xmm7    # Fix: use vmovapd instead of vmovsd for register move

.L_q_scalar_loop:
    cmpq %rbx, %r11          # j < m?
    jge .L_q_scalar_done

    vmovsd (%rax), %xmm0
    vmulsd (%rdx), %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7

    addq $8, %rax
    addq $8, %rdx
    incq %r11
    jmp .L_q_scalar_loop

.L_q_scalar_done:
    # Store q[i]
    movq %r15, %rax
    imulq $8, %r10, %rcx
    addq %rcx, %rax
    vmovsd %xmm7, (%rax)

    incq %r10
    jmp .L_q_outer

.L_q_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
