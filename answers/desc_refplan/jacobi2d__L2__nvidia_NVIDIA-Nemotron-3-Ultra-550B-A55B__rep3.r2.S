.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Total half-steps = 2 * tsteps
    shlq $1, %rdi

    # r13 = n - 1 (used for loop bounds)
    movq %rsi, %r13
    decq %r13

    # rax = vector_end = 1 + ((n-2) & -4)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax

    # Broadcast 0.2 to all lanes of ymm15
    vbroadcastsd .LC0(%rip), %ymm15

.half_step_loop:
    # Initialize row pointers for this half-step
    # Source matrix base in rdx, destination base in rcx
    leaq (%rdx,%rsi,8), %r10    # r10 = source row 1
    movq %rdx, %rbx             # rbx = source row 0
    leaq (%r10,%rsi,8), %r12    # r12 = source row 2
    leaq (%rcx,%rsi,8), %r11    # r11 = destination row 1

    # Loop over interior rows i = 1 .. n-2
    movq $1, %r8                # row index i
.row_loop:
    # Vectorized column loop: j = 1, 5, 9, ... while j < vector_end
    movq $1, %r9                # column index j
    jmp .vector_loop_check
.vector_loop:
    # Load center (row i, col j)
    vmovupd (%r10,%r9,8), %ymm0
    # Load left (col j-1)
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load right (col j+1)
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load below (row i+1, col j)
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Load above (row i-1, col j)
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to destination (row i, col j)
    vmovupd %ymm0, (%r11,%r9,8)

    addq $4, %r9
.vector_loop_check:
    cmpq %rax, %r9
    jl .vector_loop

    # Scalar remainder loop: j from current r9 to n-2
.scalar_loop:
    cmpq %r13, %r9              # r13 = n-1
    jge .end_scalar

    # Load center
    vmovsd (%r10,%r9,8), %xmm0
    # Load left
    vmovsd -8(%r10,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Load right
    vmovsd 8(%r10,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Load below
    vmovsd (%r12,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Load above
    vmovsd (%rbx,%r9,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Multiply by 0.2 (low 64 bits of ymm15)
    vmulsd %xmm15, %xmm0, %xmm0
    # Store
    vmovsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp .scalar_loop

.end_scalar:
    # Advance all row pointers by one row (8*n bytes)
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11

    incq %r8
    cmpq %r13, %r8              # r8 < n-1 ?
    jl .row_loop

    # Swap source and destination for next half-step
    xchgq %rdx, %rcx

    decq %rdi
    jnz .half_step_loop

    # Epilogue
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
