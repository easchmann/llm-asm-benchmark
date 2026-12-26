.section .rodata
.align 32
const_0_2:
    .quad 0x3FC999999999999A, 0x3FC999999999999A, 0x3FC999999999999A, 0x3FC999999999999A

.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers (rbx, r12, r13, r14 for 32-byte stack alignment)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Load constant 0.2 into ymm15
    vmovupd const_0_2(%rip), %ymm15

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Convert tsteps to half-steps
    shlq $1, %rdi                   # rdi = 2 * tsteps

    # rsi = n. Compute n_minus_1 = n - 1 in rsi.
    leaq -1(%rsi), %rsi             # rsi = n - 1

    # Compute vector loop limit rax = 1 + ((n - 2) & -4)
    # n = rsi + 1
    movq %rsi, %rax
    addq $1, %rax                   # rax = n
    subq $2, %rax                   # rax = n - 2
    andq $-4, %rax                  # rax = (n - 2) & -4
    addq $1, %rax                   # rax = 1 + ((n - 2) & -4)

    # Compute row stride in bytes (8 * n) in r14
    movq %rsi, %r14                 # r14 = n - 1
    addq $1, %r14                   # r14 = n
    shlq $3, %r14                   # r14 = 8 * n

half_step_loop:
    # Setup row pointers for interior row i=1
    # rdx = current source base, rcx = current destination base
    # r10 = source row i   (rdx + 8*n)
    # rbx = source row i-1 (rdx)
    # r12 = source row i+1 (rdx + 16*n)
    # r11 = dest   row i   (rcx + 8*n)
    movq %rdx, %r10
    addq %r14, %r10                 # r10 = rdx + 8*n
    movq %rdx, %rbx                 # rbx = rdx (row 0)
    movq %rdx, %r12
    addq %r14, %r12                 # r12 = rdx + 8*n
    addq %r14, %r12                 # r12 = rdx + 16*n
    movq %rcx, %r11
    addq %r14, %r11                 # r11 = rcx + 8*n

    # Row index i = 1
    movq $1, %r8

row_loop:
    # Column index j = 1
    movq $1, %r9

vector_loop:
    cmpq %rax, %r9
    jge scalar_loop                 # if j >= vec_limit, goto scalar

    # Vector computation (4 doubles)
    # ymm0 = center
    vmovupd (%r10,%r9,8), %ymm0
    # ymm0 += left
    vaddpd -8(%r10,%r9,8), %ymm0, %ymm0
    # ymm0 += right
    vaddpd 8(%r10,%r9,8), %ymm0, %ymm0
    # ymm0 += down (row i+1)
    vaddpd (%r12,%r9,8), %ymm0, %ymm0
    # ymm0 += up (row i-1)
    vaddpd (%rbx,%r9,8), %ymm0, %ymm0
    # ymm0 *= 0.2
    vmulpd %ymm15, %ymm0, %ymm0
    # Store to destination
    vmovupd %ymm0, (%r11,%r9,8)

    addq $4, %r9
    jmp vector_loop

scalar_loop:
    cmpq %rsi, %r9                  # rsi = n - 1
    jge row_done                    # if j >= n-1, row done

    # Scalar computation (1 double)
    # xmm0 = center
    vmovsd (%r10,%r9,8), %xmm0
    # xmm0 += left
    vaddsd -8(%r10,%r9,8), %xmm0, %xmm0
    # xmm0 += right
    vaddsd 8(%r10,%r9,8), %xmm0, %xmm0
    # xmm0 += down
    vaddsd (%r12,%r9,8), %xmm0, %xmm0
    # xmm0 += up
    vaddsd (%rbx,%r9,8), %xmm0, %xmm0
    # xmm0 *= 0.2 (low 64 bits of ymm15)
    vmulsd %xmm15, %xmm0, %xmm0
    # Store
    vmovsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp scalar_loop

row_done:
    # Advance row pointers by one row (8*n bytes)
    addq %r14, %r10
    addq %r14, %rbx
    addq %r14, %r12
    addq %r14, %r11

    incq %r8                        # i++
    cmpq %rsi, %r8                  # rsi = n - 1
    jl row_loop                     # if i < n-1, next row

    # Swap source and destination bases for next half-step
    xchgq %rdx, %rcx

    decq %rdi                       # half-steps--
    jnz half_step_loop

    # Epilogue
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
