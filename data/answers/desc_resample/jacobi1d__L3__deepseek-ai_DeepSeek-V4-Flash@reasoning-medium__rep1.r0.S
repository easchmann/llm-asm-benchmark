.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B

    # Broadcast 1/3 constant
    vbroadcastsd .one_third(%rip), %ymm0
    movsd .one_third(%rip), %xmm5

    # If n-2 <= 0, nothing to do (though n >= 3)
    movq %r13, %rax
    subq $2, %rax
    jle .return

    # Outer loop over tsteps
    xorq %rbx, %rbx      # t = 0
.outer_loop:
    cmpq %r12, %rbx
    jge .return

    # ---------------------------
    # Update B from A
    # ---------------------------
    # Pointers to interior starts: A+1, B+1
    movq %r14, %r8
    movq %r15, %r9
    addq $8, %r8
    addq $8, %r9

    # Compute number of full 4-element blocks and remainder
    movq %r13, %r10
    subq $2, %r10        # r10 = n-2
    movq %r10, %r11
    andq $3, %r11        # r11 = remainder = (n-2) % 4
    movq %r10, %rcx
    sarq $2, %rcx        # rcx = floor((n-2)/4)

    # Vector loop for B
    testq %rcx, %rcx
    jz .scalar_B
.block_B_loop:
    vmovupd -8(%r8), %ymm1   # A[i-1 .. i+2]
    vmovupd (%r8), %ymm2     # A[i   .. i+3]
    vmovupd 8(%r8), %ymm3    # A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .block_B_loop

.scalar_B:
    testq %r11, %r11
    jz .done_B
.scalar_B_loop:
    movsd -8(%r8), %xmm1
    addsd (%r8), %xmm1
    addsd 8(%r8), %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .scalar_B_loop
.done_B:

    # ---------------------------
    # Update A from B (now using updated B)
    # ---------------------------
    # Pointers to interior starts: B+1, A+1
    movq %r15, %r8
    movq %r14, %r9
    addq $8, %r8
    addq $8, %r9

    # Recompute blocks and remainder
    movq %r13, %r10
    subq $2, %r10
    movq %r10, %r11
    andq $3, %r11
    movq %r10, %rcx
    sarq $2, %rcx

    # Vector loop for A
    testq %rcx, %rcx
    jz .scalar_A
.block_A_loop:
    vmovupd -8(%r8), %ymm1   # B[i-1 .. i+2]
    vmovupd (%r8), %ymm2     # B[i   .. i+3]
    vmovupd 8(%r8), %ymm3    # B[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .block_A_loop

.scalar_A:
    testq %r11, %r11
    jz .done_A
.scalar_A_loop:
    movsd -8(%r8), %xmm1
    addsd (%r8), %xmm1
    addsd 8(%r8), %xmm1
    mulsd %xmm5, %xmm1
    movsd %xmm1, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .scalar_A_loop
.done_A:

    incq %rbx
    jmp .outer_loop

.return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.one_third:
    .double 0.333333333333333333333333333333333333
