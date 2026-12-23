.section .rodata
.align 8
.L_third:
    .double 0.333333333333333333333333333333333333

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # tsteps -> rbx, n -> r12, A -> r13, B -> r14
    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14

    # M = n - 2  (r15)
    leaq -2(%r12), %r15

    # Broadcast 1/3 into ymm1 and store scalar in xmm0
    vbroadcastsd .L_third(%rip), %ymm1
    vmovsd .L_third(%rip), %xmm0

    # t = 0, use rbp as loop counter
    xorl %ebp, %ebp

.L_t_loop:
    cmpq %rbx, %rbp
    jge .L_t_done

    # ---- First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    movq %r15, %rax
    movq %rax, %r11          # remainder = M & 3
    andq $3, %r11
    shrq $2, %rax            # vector_count = M / 4
    movq %rax, %r10

    # Set up pointers for first pass
    leaq (%r13), %rdi        # left   = A
    leaq 8(%r13), %rsi       # center = A+1
    leaq 16(%r13), %r8       # right  = A+2
    leaq 8(%r14), %r9        # dest   = B+1

    testq %r10, %r10
    jz .L_pass1_scalar

.L_pass1_vec_loop:
    vmovupd (%rdi), %ymm3    # left
    vmovupd (%rsi), %ymm2    # center
    vmovupd (%r8), %ymm4     # right
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)

    addq $32, %rdi
    addq $32, %rsi
    addq $32, %r8
    addq $32, %r9
    decq %r10
    jnz .L_pass1_vec_loop

.L_pass1_scalar:
    testq %r11, %r11
    jz .L_pass1_done
.L_pass1_scalar_loop:
    vmovsd (%rdi), %xmm3
    vaddsd (%rsi), %xmm3, %xmm3
    vaddsd (%r8), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .L_pass1_scalar_loop
.L_pass1_done:

    # ---- Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    movq %r15, %rax
    movq %rax, %r11
    andq $3, %r11
    shrq $2, %rax
    movq %rax, %r10

    # Set up pointers for second pass
    leaq (%r14), %rdi        # left   = B
    leaq 8(%r14), %rsi       # center = B+1
    leaq 16(%r14), %r8       # right  = B+2
    leaq 8(%r13), %r9        # dest   = A+1

    testq %r10, %r10
    jz .L_pass2_scalar

.L_pass2_vec_loop:
    vmovupd (%rdi), %ymm3
    vmovupd (%rsi), %ymm2
    vmovupd (%r8), %ymm4
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9)

    addq $32, %rdi
    addq $32, %rsi
    addq $32, %r8
    addq $32, %r9
    decq %r10
    jnz .L_pass2_vec_loop

.L_pass2_scalar:
    testq %r11, %r11
    jz .L_pass2_done
.L_pass2_scalar_loop:
    vmovsd (%rdi), %xmm3
    vaddsd (%rsi), %xmm3, %xmm3
    vaddsd (%r8), %xmm3, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .L_pass2_scalar_loop
.L_pass2_done:

    # Increment t and loop again
    incq %rbp
    jmp .L_t_loop

.L_t_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi1d, .-jacobi1d
