.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing registers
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
    shlq    $3, %rsi               # m8 = m * 8

    # ============================================================
    # Compute q = A * p
    # ============================================================
    movq    %r14, %rdi             # row_start = A
    movq    %rbx, %r9              # q_ptr = q
    xorq    %rcx, %rcx             # i = 0

.L_q_outer:
    cmpq    %r13, %rcx
    jge     .L_q_done

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0
    movq    %rdi, %r8              # row_ptr = row_start
    movq    %rbp, %rdx             # p_ptr = p

    movq    %r10, %rax             # vector loop counter
    testq   %rax, %rax
    jz      .L_q_remainder

.L_q_vector:
    vmovupd (%r8), %ymm1           # load 4 doubles from A
    vmovupd (%rdx), %ymm2          # load 4 doubles from p
    vfmadd231pd %ymm1, %ymm2, %ymm0 # acc += A * p
    addq    $32, %r8
    addq    $32, %rdx
    decq    %rax
    jnz     .L_q_vector

.L_q_remainder:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = sum of 4 elements

    # Scalar remainder
    movq    %r12, %rax
    andq    $3, %rax               # remainder = m % 4
    testq   %rax, %rax
    jz      .L_q_store

.L_q_rem_loop:
    vmovsd  (%r8), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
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
    # Compute s = A^T * r  (via s += A^T * r, starting from zero)
    # ============================================================
    # Zero s
    movq    %r15, %r8              # s_ptr = s
    movq    %r10, %rax             # vector_count
    testq   %rax, %rax
    jz      .L_s_zero_rem
    vxorpd  %ymm0, %ymm0, %ymm0
.L_s_zero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .L_s_zero_vec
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
    testq   %rax, %rax
    jz      .L_s_remainder

.L_s_vector:
    vmovupd (%r9), %ymm1           # load s segment
    vmovupd (%r8), %ymm2           # load A segment
    vfmadd231pd %ymm2, %ymm0, %ymm1 # s += A * r[i]
    vmovupd %ymm1, (%r9)           # store s segment
    addq    $32, %r8
    addq    $32, %r9
    decq    %rax
    jnz     .L_s_vector

.L_s_remainder:
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_s_next_row

.L_s_rem_loop:
    vmovsd  (%r8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r9), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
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
