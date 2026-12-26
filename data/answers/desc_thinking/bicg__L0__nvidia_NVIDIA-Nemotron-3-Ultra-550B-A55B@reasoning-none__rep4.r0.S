.text
.globl bicg
.type bicg, @function
bicg:
    # System V AMD64 ABI register usage:
    # RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p
    # [RSP+8] = r (7th argument on stack)

    pushq   %rbp
    movq    %rsp, %rbp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers for the main loop
    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r12        # r12 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    # r8  = q (already in register)
    # r9  = p (already in register)
    movq    16(%rbp), %rbx    # rbx = r (from stack: rbp+8=ret, rbp+16=arg7)

    # ---------------------------------------------------------
    # 1. Initialize s[0..m-1] = 0.0
    # ---------------------------------------------------------
    testq   %r13, %r13
    jle     .L_init_q         # m >= 1 per problem statement, but safe check

    pxor    %xmm0, %xmm0      # xmm0 = 0.0
    movq    %r15, %rdi        # rdi = s (destination)
    movq    %r13, %rcx        # rcx = m (count)
    xorl    %eax, %eax        # rax = 0 (index)

.L_init_s_vec:
    cmpq    $4, %rcx
    jl      .L_init_s_scalar
    movups  %xmm0, (%rdi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_init_s_vec

.L_init_s_scalar:
    testq   %rcx, %rcx
    je      .L_init_q
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .L_init_s_scalar

.L_init_q:
    # ---------------------------------------------------------
    # 2. Initialize q[0..n-1] = 0.0
    # ---------------------------------------------------------
    testq   %r12, %r12
    jle     .L_main_loop_done

    movq    %r8, %rdi         # rdi = q (destination)
    movq    %r12, %rcx        # rcx = n (count)
    xorl    %eax, %eax        # rax = 0 (index)

.L_init_q_vec:
    cmpq    $4, %rcx
    jl      .L_init_q_scalar
    movups  %xmm0, (%rdi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_init_q_vec

.L_init_q_scalar:
    testq   %rcx, %rcx
    je      .L_main_loop
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    decq    %rcx
    jmp     .L_init_q_scalar

    # ---------------------------------------------------------
    # 3. Main Computation Loops
    #    for i in 0..n-1:
    #       q[i] = sum_j A[i*m+j] * p[j]
    #       for j in 0..m-1:
    #          s[j] += r[i] * A[i*m+j]
    # ---------------------------------------------------------
.L_main_loop:
    # Loop over i (rows) in r12 (n)
    xorq    %rbp, %rbp        # rbp = i = 0

.L_outer_loop:
    cmpq    %r12, %rbp
    jge     .L_main_loop_done

    # --- Compute q[i] = sum_j A[i*m+j] * p[j] ---
    # Address of row i: A + i*m*8
    movq    %rbp, %rax
    imulq   %r13, %rax        # rax = i * m
    leaq    (%r14,%rax,8), %rsi   # rsi = &A[i*m] (row pointer)

    # Vectorized dot product for q[i]
    pxor    %xmm1, %xmm1      # xmm1 = accumulator (q_i) low
    pxor    %xmm2, %xmm2      # xmm2 = accumulator (q_i) high
    xorq    %rax, %rax        # rax = j = 0

    testq   %r13, %r13
    jle     .L_q_store

.L_q_vec_loop:
    cmpq    %r13, %rax
    jge     .L_q_h_add
    leaq    32(%rax), %rcx
    cmpq    %r13, %rcx
    jg      .L_q_h_add

    # Load 4 elements from A (row) and 4 from p
    movupd  (%rsi,%rax,8), %xmm3
    movupd  (%r9,%rax,8), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm1

    movupd  16(%rsi,%rax,8), %xmm3
    movupd  16(%r9,%rax,8), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2

    addq    $4, %rax
    jmp     .L_q_vec_loop

.L_q_h_add:
    # Horizontal add xmm1 and xmm2 -> scalar sum
    addpd   %xmm2, %xmm1
    haddpd  %xmm1, %xmm1      # xmm1[0] = sum

.L_q_scalar_loop:
    cmpq    %r13, %rax
    jge     .L_q_store
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   (%r9,%rax,8), %xmm3
    addsd   %xmm3, %xmm1
    incq    %rax
    jmp     .L_q_scalar_loop

.L_q_store:
    movsd   %xmm1, (%r8,%rbp,8) # q[i] = sum

    # --- Update s: s[j] += r[i] * A[i*m+j] for all j ---
    movsd   (%rbx,%rbp,8), %xmm5  # xmm5 = r[i] (broadcast)
    movapd  %xmm5, %xmm6          # copy for unrolling (process 2 doubles at a time)

    movq    %r15, %rdi            # rdi = s (destination base)
    xorq    %rax, %rax            # rax = j = 0

    testq   %r13, %r13
    jle     .L_next_i

.L_s_vec_loop:
    cmpq    %r13, %rax
    jge     .L_s_scalar_loop
    leaq    32(%rax), %rcx
    cmpq    %r13, %rcx
    jg      .L_s_scalar_loop

    # Load 4 doubles from A row (2 xmm registers)
    movupd  (%rsi,%rax,8), %xmm0
    movupd  16(%rsi,%rax,8), %xmm1

    # Multiply by r[i]
    mulpd   %xmm5, %xmm0
    mulpd   %xmm6, %xmm1

    # Load current s, add, store
    addpd   (%rdi,%rax,8), %xmm0
    addpd   16(%rdi,%rax,8), %xmm1
    movupd  %xmm0, (%rdi,%rax,8)
    movupd  %xmm1, 16(%rdi,%rax,8)

    addq    $4, %rax
    jmp     .L_s_vec_loop

.L_s_scalar_loop:
    cmpq    %r13, %rax
    jge     .L_next_i
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .L_s_scalar_loop

.L_next_i:
    incq    %rbp
    jmp     .L_outer_loop

.L_main_loop_done:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
