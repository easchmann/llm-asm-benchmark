.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps (2 * tsteps)
    salq $1, %rdi

    # Broadcast 0.2 to ymm15
    vmovupd const_0_2(%rip), %ymm15

    # Compute vector_end = 1 + ((n - 2) & -4) in rax
    movq %rsi, %rax
    subq $2, %rax            # n - 2
    andq $-4, %rax           # (n - 2) & -4
    addq $1, %rax            # 1 + ((n - 2) & -4)

    # Compute n_minus_1 = n - 1 in r13
    movq %rsi, %r13
    decq %r13                # n - 1

half_step_loop:
    # Setup row pointers for row i = 1
    # r10 = source row 1 (rdx + n*8)
    leaq (%rdx,%rsi,8), %r10
    # rbx = source row 0 (rdx)
    movq %rdx, %rbx
    # r12 = source row 2 (rdx + n*16) - use two leaq because scale max is 8
    leaq (%rdx,%rsi,8), %r12
    leaq (%r12,%rsi,8), %r12
    # r11 = dest row 1 (rcx + n*8)
    leaq (%rcx,%rsi,8), %r11

    # Row index i = 1
    movq $1, %r8

row_loop:
    # Column index j = 1
    movq $1, %r9

    # Vector loop: process 4 columns at a time while j < vector_end
    cmpq %rax, %r9
    jge scalar_loop

vector_loop:
    # Load center (row i, col j)
    vmovupd (%r10,%r9,8), %ymm0
    # Add left (col j-1)
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Add right (col j+1)
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Add up (row i-1, col j)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Add down (row i+1, col j)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to dest (row i, col j)
    vmovupd %ymm0, (%r11,%r9,8)

    # Next 4 columns
    addq $4, %r9
    cmpq %rax, %r9
    jl vector_loop

scalar_loop:
    # Scalar loop: process remaining columns while j < n-1
    cmpq %r13, %r9
    jge end_row

    # Load center
    movsd (%r10,%r9,8), %xmm0
    # Add left
    addsd -8(%r10,%r9,8), %xmm0
    # Add right
    addsd 8(%r10,%r9,8), %xmm0
    # Add up
    addsd (%rbx,%r9,8), %xmm0
    # Add down
    addsd (%r12,%r9,8), %xmm0
    # Multiply by 0.2
    mulsd const_0_2(%rip), %xmm0
    # Store
    movsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp scalar_loop

end_row:
    # Advance all row pointers by one row (n*8 bytes)
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11

    # Next row
    incq %r8
    cmpq %r13, %r8
    jl row_loop

    # Swap source and destination matrices for next half-step
    xchgq %rdx, %rcx

    # Next half-step
    decq %rdi
    jnz half_step_loop

    # Restore registers and return
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
