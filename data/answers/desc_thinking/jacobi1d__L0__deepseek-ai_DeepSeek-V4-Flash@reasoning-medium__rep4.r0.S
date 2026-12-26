    .section .rodata
.L_third:
    .double 0.33333333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up arguments
    movq %rdi, %r8          # tsteps
    movq %rsi, %r9          # n
    movq %rdx, %r10         # A
    movq %rcx, %r11         # B

    # m = n - 2
    leaq -2(%r9), %r12
    # vector_count = m / 4
    movq %r12, %r13
    sarq $2, %r13
    # remainder = m % 4
    movq %r12, %r14
    andq $3, %r14

    # Load 1/3 into ymm3 (broadcast)
    movsd .L_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm3

    # Outer loop over tsteps
    testq %r8, %r8
    jz .Ldone
.Louter_loop:

    # ---------- B update from A ----------
    # Vector part
    testq %r13, %r13
    jz .Lb_vec_done
    leaq (%r10), %r15          # A_prev = A
    leaq 8(%r10), %rax         # A_cur  = A+1
    leaq 16(%r10), %rbx        # A_next = A+2
    leaq 8(%r11), %rcx         # B_dest = B+1
    movq %r13, %rdx
.Lb_vec_loop:
    vmovupd (%r15), %ymm0
    vmovupd (%rax), %ymm1
    vmovupd (%rbx), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq $32, %r15
    addq $32, %rax
    addq $32, %rbx
    addq $32, %rcx
    decq %rdx
    jnz .Lb_vec_loop
.Lb_vec_done:

    # Tail part (remainder)
    testq %r14, %r14
    jz .Lb_tail_done
    movq %r13, %rdx
    shlq $2, %rdx              # vector_count * 4
    leaq (%r10,%rdx,8), %r15   # A_prev
    leaq 8(%r10,%rdx,8), %rax  # A_cur
    leaq 16(%r10,%rdx,8), %rbx # A_next
    leaq 8(%r11,%rdx,8), %rcx  # B_dest
    movq %r14, %rdx
.Lb_tail_loop:
    movsd (%r15), %xmm0
    movsd (%rax), %xmm1
    movsd (%rbx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %r15
    addq $8, %rax
    addq $8, %rbx
    addq $8, %rcx
    decq %rdx
    jnz .Lb_tail_loop
.Lb_tail_done:

    # ---------- A update from B ----------
    # Vector part
    testq %r13, %r13
    jz .La_vec_done
    leaq (%r11), %r15          # B_prev = B
    leaq 8(%r11), %rax         # B_cur  = B+1
    leaq 16(%r11), %rbx        # B_next = B+2
    leaq 8(%r10), %rcx         # A_dest = A+1
    movq %r13, %rdx
.La_vec_loop:
    vmovupd (%r15), %ymm0
    vmovupd (%rax), %ymm1
    vmovupd (%rbx), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq $32, %r15
    addq $32, %rax
    addq $32, %rbx
    addq $32, %rcx
    decq %rdx
    jnz .La_vec_loop
.La_vec_done:

    # Tail part (remainder)
    testq %r14, %r14
    jz .La_tail_done
    movq %r13, %rdx
    shlq $2, %rdx
    leaq (%r11,%rdx,8), %r15   # B_prev
    leaq 8(%r11,%rdx,8), %rax  # B_cur
    leaq 16(%r11,%rdx,8), %rbx # B_next
    leaq 8(%r10,%rdx,8), %rcx  # A_dest
    movq %r14, %rdx
.La_tail_loop:
    movsd (%r15), %xmm0
    movsd (%rax), %xmm1
    movsd (%rbx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %r15
    addq $8, %rax
    addq $8, %rbx
    addq $8, %rcx
    decq %rdx
    jnz .La_tail_loop
.La_tail_done:

    # Next timestep
    decq %r8
    jnz .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size jacobi1d, .-jacobi1d
