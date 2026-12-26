.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before modifying %rsp
    movq    8(%rsp), %r11          # r

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers
    movq    %rdi, %r12             # m
    movq    %rsi, %r13             # n
    movq    %rdx, %r14             # A
    movq    %rcx, %r15             # s
    movq    %r8,  %rbx             # q
    movq    %r9,  %rbp             # p

    # Precompute constants
    movq    %r12, %r10
    shrq    $2, %r10               # vector_count = m / 4
    movq    %r12, %rsi
    shlq    $3, %rsi               # m8 = m * 8 (row stride in bytes)

    # ============================================================
    # Compute q = A * p
    # q has n elements, A is n x m, p has m elements
    # ============================================================
    movq    %r14, %rdi             # row_start = A
    movq    %rbx, %r9              # q_ptr = q
    xorq    %rcx, %rcx             # i = 0 (row index)

.L_q_outer:
    cmpq    %r13, %rcx
    jge     .L_q_done

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0
    movq    %rdi, %r8              # row_ptr = row_start
    movq    %rbp, %rdx             # p_ptr = p
    movq    %r10, %rax             # vector loop counter

.L_q_vector:
    testq   %rax, %rax
    jz      .L_q_hsum

    vmovupd (%r8), %ymm1           # load 4 doubles from A
    vmovupd (%rdx), %ymm2          # load 4 doubles from p
    vmulpd  %ymm1, %ymm2, %ymm2    # ymm2 = A * p
    vaddpd  %ymm2, %ymm0, %ymm0    # acc += A * p
    addq    $32, %r8
    addq    $32, %rdx
    decq    %rax
    jmp     .L_q_vector

.L_q_hsum:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0    # sum pairs
    vhaddpd %xmm0, %xmm0, %xmm0    # sum final pair -> low 64 bits

    # Scalar remainder
    movq    %r12, %rax
    andq    $3, %rax               # remainder = m % 4
    testq   %rax, %rax
    jz      .L_q_store

.L_q_rem_loop:
    vmovsd  (%r8), %xmm1           # load A element
    vmulsd  (%rdx), %xmm1, %xmm1   # multiply by p element
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate
    addq    $8, %r8
    addq    $8, %rdx
    decq    %rax
    jnz     .L_q_rem_loop

.L_q_store:
    vmovsd  %xmm0, (%r9)           # store q[i]

    addq    %rsi, %rdi             # row_start += m*8
    addq    $8, %r9                # q_ptr += 8
    incq    %rcx
    jmp     .L_q_outer

.L_q_done:

    # ============================================================
    # Compute s = A^T * r
    # s has m elements, A^T is m x n, r has n elements
    # ============================================================
    # Zero s
    movq    %r15, %r8              # s_ptr = s
    movq    %r10, %rax             # vector_count
    vxorpd  %ymm0, %ymm0, %ymm0

.L_s_zero_vec:
    testq   %rax, %rax
    jz      .L_s_zero_rem
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jmp     .L_s_zero_vec

.L_s_zero_rem:
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_s_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
.L_s_zero_rem_loop:
    vmovsd  %xmm0, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .L_s_zero_rem_loop

.L_s_zero_done:

    # Accumulate s += A^T * r
    movq    %r14, %rdi             # row_start = A
    xorq    %rcx, %rcx             # i = 0

.L_s_outer:
    cmpq    %r13, %rcx
    jge     .L_s_done

    # Broadcast r[i]
    vmovsd  (%r11,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [r[i], r[i], r[i], r[i]]

    movq    %rdi, %r8              # row_ptr
    movq    %r15, %r9              # s_ptr
    movq    %r10, %rax             # vector loop counter

.L_s_vector:
    testq   %rax, %rax
    jz      .L_s_remainder

    vmovupd (%r9), %ymm1           # load s segment
    vmovupd (%r8), %ymm2           # load A segment
    vmulpd  %ymm0, %ymm2, %ymm2    # ymm2 = A * r[i]
    vaddpd  %ymm2, %ymm1, %ymm1    # s += A * r[i]
    vmovupd %ymm1, (%r9)           # store s segment
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jmp     .L_s_vector

.L_s_remainder:
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_s_next_row

.L_s_rem_loop:
    vmovsd  (%r8), %xmm1           # load A element
    vmulsd  %xmm0, %xmm1, %xmm1    # multiply by r[i] (in xmm0 low)
    vaddsd  (%r9), %xmm1, %xmm1    # add s element
    vmovsd  %xmm1, (%r9)           # store s element
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .L_s_rem_loop

.L_s_next_row:
    addq    %rsi, %rdi             # row_start += m*8
    incq    %rcx
    jmp     .L_s_outer

.L_s_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
