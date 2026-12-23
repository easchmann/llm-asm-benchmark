.section .text
.globl mm3
.type mm3, @function
.align 16
mm3:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp                # space for saved arguments

    # Save register arguments (rdi, rsi, rdx, rcx, r8, r9)
    movq %rdi, (%rsp)             # ni
    movq %rsi, 8(%rsp)            # nj
    movq %rdx, 16(%rsp)           # nk
    movq %rcx, 24(%rsp)           # nl
    movq %r8, 32(%rsp)            # nm
    movq %r9, 40(%rsp)            # E

    # Save stack arguments (original stack: return addr at 8(%rbp), then args)
    movq 16(%rbp), %rax           # A
    movq %rax, 48(%rsp)
    movq 24(%rbp), %rax           # B
    movq %rax, 56(%rsp)
    movq 32(%rbp), %rax           # F
    movq %rax, 64(%rsp)
    movq 40(%rbp), %rax           # C
    movq %rax, 72(%rsp)
    movq 48(%rbp), %rax           # D
    movq %rax, 80(%rsp)
    movq 56(%rbp), %rax           # G
    movq %rax, 88(%rsp)

    ################################################################
    # Multiplication 1: E = A * B   (ni x nk * nk x nj -> ni x nj)
    ################################################################
    movq (%rsp), %rbp             # ni -> M (i counter)
    movq 16(%rsp), %r11           # nk -> K
    movq 8(%rsp), %r12            # nj -> N
    movq 40(%rsp), %r9            # E  -> output
    movq 48(%rsp), %rax           # A
    movq 56(%rsp), %rbx           # B

    # N8 = N*8, K8 = K*8, vec_count = N/4
    movq %r12, %r14
    shlq $3, %r14                 # r14 = nj*8
    movq %r11, %r15
    shlq $3, %r15                 # r15 = nk*8
    movq %r14, %r10
    shrq $5, %r10                 # r10 = nj/4

    # Zero E (size ni * nj)
    movq %rbp, %rdx
    imulq %r12, %rdx              # rdx = ni * nj
    movq %r9, %rdi
    movq %rdx, %rcx
    shrq $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    testq %rcx, %rcx
    jz .L_zero1_scalar
.L_zero1_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_zero1_vec
.L_zero1_scalar:
    andq $3, %rdx
    jz .L_after_zero1
.L_zero1_scalar_loop:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rdx
    jnz .L_zero1_scalar_loop
.L_after_zero1:

    # Main multiplication loops
    testq %rbp, %rbp
    jz .L_after_mul1
    movq %rax, %rcx               # A_row_ptr
    movq %r9, %r8                 # C_row_ptr (E)
.L_mul1_i_loop:
    xorq %rsi, %rsi               # k = 0
    movq %rbx, %r13               # B_row_ptr
    testq %r11, %r11              # K
    jz .L_mul1_i_loop_next
.L_mul1_k_loop:
    vmovsd (%rcx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r10, %rdx               # vec_count
    xorq %rdi, %rdi               # byte offset
    testq %rdx, %rdx
    jz .L_mul1_scalar_loop
.L_mul1_vec_loop:
    vmovupd (%r13,%rdi), %ymm2
    vmovupd (%r8,%rdi), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rdi)
    addq $32, %rdi
    decq %rdx
    jnz .L_mul1_vec_loop
.L_mul1_scalar_loop:
    cmpq %r14, %rdi
    jae .L_mul1_k_loop_next
    vmovsd (%r13,%rdi), %xmm2
    vmovsd (%r8,%rdi), %xmm3
    vmulsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm3
    vmovsd %xmm3, (%r8,%rdi)
    addq $8, %rdi
    cmpq %r14, %rdi
    jb .L_mul1_scalar_loop
.L_mul1_k_loop_next:
    incq %rsi
    cmpq %r11, %rsi
    jge .L_mul1_i_loop_next
    addq %r14, %r13               # B_row_ptr += nj*8
    jmp .L_mul1_k_loop
.L_mul1_i_loop_next:
    addq %r15, %rcx               # A_row_ptr += nk*8
    addq %r14, %r8                # C_row_ptr += nj*8
    decq %rbp
    jnz .L_mul1_i_loop
.L_after_mul1:

    ################################################################
    # Multiplication 2: F = C * D   (nj x nm * nm x nl -> nj x nl)
    ################################################################
    movq 8(%rsp), %rbp            # nj -> M
    movq 32(%rsp), %r11           # nm -> K
    movq 24(%rsp), %r12           # nl -> N
    movq 64(%rsp), %r9            # F  -> output
    movq 72(%rsp), %rax           # C
    movq 80(%rsp), %rbx           # D

    movq %r12, %r14
    shlq $3, %r14                 # r14 = nl*8
    movq %r11, %r15
    shlq $3, %r15                 # r15 = nm*8
    movq %r14, %r10
    shrq $5, %r10                 # r10 = nl/4

    # Zero F (size nj * nl)
    movq %rbp, %rdx
    imulq %r12, %rdx
    movq %r9, %rdi
    movq %rdx, %rcx
    shrq $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    testq %rcx, %rcx
    jz .L_zero2_scalar
.L_zero2_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_zero2_vec
.L_zero2_scalar:
    andq $3, %rdx
    jz .L_after_zero2
.L_zero2_scalar_loop:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rdx
    jnz .L_zero2_scalar_loop
.L_after_zero2:

    testq %rbp, %rbp
    jz .L_after_mul2
    movq %rax, %rcx
    movq %r9, %r8
.L_mul2_i_loop:
    xorq %rsi, %rsi
    movq %rbx, %r13
    testq %r11, %r11
    jz .L_mul2_i_loop_next
.L_mul2_k_loop:
    vmovsd (%rcx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r10, %rdx
    xorq %rdi, %rdi
    testq %rdx, %rdx
    jz .L_mul2_scalar_loop
.L_mul2_vec_loop:
    vmovupd (%r13,%rdi), %ymm2
    vmovupd (%r8,%rdi), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rdi)
    addq $32, %rdi
    decq %rdx
    jnz .L_mul2_vec_loop
.L_mul2_scalar_loop:
    cmpq %r14, %rdi
    jae .L_mul2_k_loop_next
    vmovsd (%r13,%rdi), %xmm2
    vmovsd (%r8,%rdi), %xmm3
    vmulsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm3
    vmovsd %xmm3, (%r8,%rdi)
    addq $8, %rdi
    cmpq %r14, %rdi
    jb .L_mul2_scalar_loop
.L_mul2_k_loop_next:
    incq %rsi
    cmpq %r11, %rsi
    jge .L_mul2_i_loop_next
    addq %r14, %r13
    jmp .L_mul2_k_loop
.L_mul2_i_loop_next:
    addq %r15, %rcx
    addq %r14, %r8
    decq %rbp
    jnz .L_mul2_i_loop
.L_after_mul2:

    ################################################################
    # Multiplication 3: G = E * F   (ni x nj * nj x nl -> ni x nl)
    ################################################################
    movq (%rsp), %rbp             # ni -> M
    movq 8(%rsp), %r11            # nj -> K
    movq 24(%rsp), %r12           # nl -> N
    movq 88(%rsp), %r9            # G  -> output
    movq 40(%rsp), %rax           # E
    movq 64(%rsp), %rbx           # F

    movq %r12, %r14
    shlq $3, %r14                 # r14 = nl*8
    movq %r11, %r15
    shlq $3, %r15                 # r15 = nj*8
    movq %r14, %r10
    shrq $5, %r10                 # r10 = nl/4

    # Zero G (size ni * nl)
    movq %rbp, %rdx
    imulq %r12, %rdx
    movq %r9, %rdi
    movq %rdx, %rcx
    shrq $2, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    testq %rcx, %rcx
    jz .L_zero3_scalar
.L_zero3_vec:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .L_zero3_vec
.L_zero3_scalar:
    andq $3, %rdx
    jz .L_after_zero3
.L_zero3_scalar_loop:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rdx
    jnz .L_zero3_scalar_loop
.L_after_zero3:

    testq %rbp, %rbp
    jz .L_after_mul3
    movq %rax, %rcx
    movq %r9, %r8
.L_mul3_i_loop:
    xorq %rsi, %rsi
    movq %rbx, %r13
    testq %r11, %r11
    jz .L_mul3_i_loop_next
.L_mul3_k_loop:
    vmovsd (%rcx,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %r10, %rdx
    xorq %rdi, %rdi
    testq %rdx, %rdx
    jz .L_mul3_scalar_loop
.L_mul3_vec_loop:
    vmovupd (%r13,%rdi), %ymm2
    vmovupd (%r8,%rdi), %ymm3
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rdi)
    addq $32, %rdi
    decq %rdx
    jnz .L_mul3_vec_loop
.L_mul3_scalar_loop:
    cmpq %r14, %rdi
    jae .L_mul3_k_loop_next
    vmovsd (%r13,%rdi), %xmm2
    vmovsd (%r8,%rdi), %xmm3
    vmulsd %xmm1, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm3
    vmovsd %xmm3, (%r8,%rdi)
    addq $8, %rdi
    cmpq %r14, %rdi
    jb .L_mul3_scalar_loop
.L_mul3_k_loop_next:
    incq %rsi
    cmpq %r11, %rsi
    jge .L_mul3_i_loop_next
    addq %r14, %r13
    jmp .L_mul3_k_loop
.L_mul3_i_loop_next:
    addq %r15, %rcx
    addq %r14, %r8
    decq %rbp
    jnz .L_mul3_i_loop
.L_after_mul3:

    # Cleanup
    vzeroupper
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
