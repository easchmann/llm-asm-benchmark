.section .rodata
.align 8
.LC0:
    .double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    push %r12
    push %r13

    # Compute vec_count = (n-2)/4, remainder = (n-2)%4
    mov %rsi, %rax          # n
    sub $2, %rax            # n-2
    mov %rax, %r12
    shr $2, %r12            # vec_count = (n-2)/4
    and $3, %rax            # remainder = (n-2)&3
    mov %rax, %r13

    # Load constant 1/3 into ymm5 (broadcast to all 4 lanes)
    vbroadcastsd .LC0(%rip), %ymm5

outer_loop:
    # ---------- Update B from A ----------
    # Vector loop (4 elements per iteration)
    mov $8, %r8             # byte offset for index 1 (8 bytes)
    mov %r12, %r9           # vector counter
    test %r9, %r9
    jz 1f                   # skip if vec_count == 0
vector_loop_B:
    vmovupd -8(%rdx,%r8), %ymm0   # A[i-1 .. i+2]
    vmovupd (%rdx,%r8), %ymm1     # A[i   .. i+3]
    vmovupd 8(%rdx,%r8), %ymm2    # A[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0    # multiply by 1/3
    vmovupd %ymm0, (%rcx,%r8)     # store to B[i .. i+3]
    add $32, %r8                  # advance by 4 doubles = 32 bytes
    dec %r9
    jnz vector_loop_B

1:  # Scalar remainder loop for B
    mov %r13, %r10
    test %r10, %r10
    jz 2f
scalar_loop_B:
    movsd -8(%rdx,%r8), %xmm0
    addsd (%rdx,%r8), %xmm0
    addsd 8(%rdx,%r8), %xmm0
    mulsd %xmm5, %xmm0            # xmm5 holds 1/3 (low 64 bits of ymm5)
    movsd %xmm0, (%rcx,%r8)
    add $8, %r8
    dec %r10
    jnz scalar_loop_B

2:  # ---------- Update A from B ----------
    # Vector loop
    mov $8, %r8
    mov %r12, %r9
    test %r9, %r9
    jz 3f
vector_loop_A:
    vmovupd -8(%rcx,%r8), %ymm0   # B[i-1 .. i+2]
    vmovupd (%rcx,%r8), %ymm1     # B[i   .. i+3]
    vmovupd 8(%rcx,%r8), %ymm2    # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8)     # store to A[i .. i+3]
    add $32, %r8
    dec %r9
    jnz vector_loop_A

3:  # Scalar remainder loop for A
    mov %r13, %r10
    test %r10, %r10
    jz 4f
scalar_loop_A:
    movsd -8(%rcx,%r8), %xmm0
    addsd (%rcx,%r8), %xmm0
    addsd 8(%rcx,%r8), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx,%r8)
    add $8, %r8
    dec %r10
    jnz scalar_loop_A

4:  # Decrement outer loop counter
    dec %rdi
    jnz outer_loop

    pop %r13
    pop %r12
    ret

.size jacobi1d, .-jacobi1d
