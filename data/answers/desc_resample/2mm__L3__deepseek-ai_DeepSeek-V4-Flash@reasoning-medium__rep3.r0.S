.text
.globl mm2
mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save sizes
    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl

    # Load stack arguments
    movq 56(%rsp), %rbp   # B
    movq 64(%rsp), %rbx   # C
    movq 72(%rsp), %rdi   # D

    # Allocate local storage
    subq $32, %rsp

    # Store pointers and nl for later
    movq %rbp, 0(%rsp)    # B
    movq %rbx, 8(%rsp)    # C
    movq %rdi, 16(%rsp)   # D
    movq %r15, 24(%rsp)   # nl

    # Preserve alpha and beta
    movsd %xmm0, %xmm10   # alpha
    movsd %xmm1, %xmm11   # beta

    # -----------------------------
    # tmp = A * B   (ni x nj)
    # -----------------------------
    movq %r13, %r15
    shlq $3, %r15         # stride1 = nj*8  (for B column step)

    xorq %rsi, %rsi       # i = 0
.L1_i_loop:
    cmpq %r12, %rsi
    jge .L1_end_i

    # A_row = A + i*nk*8
    movq %rsi, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %r10

    # T_row = tmp + i*nj*8
    movq %rsi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r11

    xorq %rdi, %rdi       # j = 0
.L1_j_loop:
    cmpq %r13, %rdi
    jge .L1_end_j

    # B_ptr = B + j*8
    movq %rdi, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rbx

    movq %r10, %rcx       # A_ptr = A_row
    xorq %rdx, %rdx       # k = 0
    xorpd %xmm0, %xmm0    # sum = 0.0

.L1_k_loop:
    cmpq %r14, %rdx
    jge .L1_end_k

    movsd (%rcx), %xmm1   # A_elem
    movsd (%rbx), %xmm2   # B_elem
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq $8, %rcx         # A_ptr++
    addq %r15, %rbx       # B_ptr += nj*8
    incq %rdx
    jmp .L1_k_loop
.L1_end_k:

    # tmp[i][j] = sum
    movq %rdi, %rax
    shlq $3, %rax
    movsd %xmm0, (%r11,%rax)

    incq %rdi
    jmp .L1_j_loop
.L1_end_j:

    incq %rsi
    jmp .L1_i_loop
.L1_end_i:

    # -----------------------------
    # D = beta*D + alpha*(tmp*C)
    # -----------------------------
    # Restore nl, C, D
    movq 24(%rsp), %r15   # nl
    movq 8(%rsp), %rbp    # C
    movq 16(%rsp), %rbx   # D

    # stride2 = nl*8  (for C column step)
    movq %r15, %r14
    shlq $3, %r14

    xorq %rsi, %rsi       # i = 0
.L2_i_loop:
    cmpq %r12, %rsi
    jge .L2_end_i

    # T_row = tmp + i*nj*8
    movq %rsi, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r10

    # D_row = D + i*nl*8
    movq %rsi, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %r11

    xorq %rdi, %rdi       # l = 0
.L2_l_loop:
    cmpq %r15, %rdi
    jge .L2_end_l

    xorpd %xmm0, %xmm0    # sum = 0.0

    movq %r10, %rcx       # T_ptr = T_row
    # C_ptr = C + l*8
    movq %rdi, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx

    xorq %rbx, %rbx       # j = 0
.L2_j_loop:
    cmpq %r13, %rbx
    jge .L2_end_j

    movsd (%rcx), %xmm1   # T_elem
    movsd (%rdx), %xmm2   # C_elem
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq $8, %rcx         # T_ptr++
    addq %r14, %rdx       # C_ptr += nl*8
    incq %rbx
    jmp .L2_j_loop
.L2_end_j:

    # D[i][l] = beta*D[i][l] + alpha*sum
    movq %rdi, %rax
    shlq $3, %rax
    movsd (%r11,%rax), %xmm1   # D_old
    mulsd %xmm11, %xmm1        # beta*D_old
    mulsd %xmm10, %xmm0        # alpha*sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rax)

    incq %rdi
    jmp .L2_l_loop
.L2_end_l:

    incq %rsi
    jmp .L2_i_loop
.L2_end_i:

    # Restore stack and registers
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
