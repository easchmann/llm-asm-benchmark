.section .rodata
.align 8
const_0_2: .quad 0x3fc999999999999a   // 0.2 as double

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %rbp

    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    // Convert tsteps to half-steps: 2 * tsteps
    shlq $1, %rdi

    // Compute n-1 in rbp (row loop limit)
    movq %rsi, %rbp
    decq %rbp                 // n-1

    // Compute vector loop end: rax = 1 + ((n - 2) & -4)
    movq %rsi, %rax
    subq $2, %rax             // n-2
    andq $-4, %rax            // round down to multiple of 4
    addq $1, %rax             // 1 + ((n-2) & -4)

    // Broadcast 0.2 to ymm15
    vmovsd const_0_2(%rip), %xmm0
    vpbroadcastsd %xmm0, %ymm15

half_step_loop:
    // Set up row pointers for the first interior row (i=1)
    // r10 = source row 1 (rdx + 8*n)
    // rbx = source row 0 (rdx)
    // r12 = source row 2 (rdx + 16*n)
    // r11 = dest row 1 (rcx + 8*n)
    leaq (%rdx,%rsi,8), %r10        // rdx + 8*n
    movq %rdx, %rbx
    leaq (%rdx,%rsi,8), %r12        // rdx + 8*n
    addq %r12, %r12                 // rdx + 16*n
    leaq (%rcx,%rsi,8), %r11        // rcx + 8*n

    // Row index i in r8, start at 1
    movq $1, %r8

row_loop:
    // Column index j in r9, start at 1
    movq $1, %r9

    // Vectorized part: j from 1 to rax-1, step 4
    cmpq %rax, %r9
    jge scalar_part

vector_loop:
    // Load center (row i, columns j..j+3)
    vmovupd (%r10,%r9,8), %ymm0
    // Load left (row i, columns j-1..j+2)
    vmovupd -8(%r10,%r9,8), %ymm1
    // Load right (row i, columns j+1..j+4)
    vmovupd 8(%r10,%r9,8), %ymm2
    // Load up (row i-1, columns j..j+3)
    vmovupd (%rbx,%r9,8), %ymm3
    // Load down (row i+1, columns j..j+3)
    vmovupd (%r12,%r9,8), %ymm4

    // Sum: center + left + right + up + down
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    // Multiply by 0.2
    vmulpd %ymm15, %ymm0, %ymm0

    // Store to destination row i, columns j..j+3
    vmovupd %ymm0, (%r11,%r9,8)

    // Increment j by 4
    addq $4, %r9
    cmpq %rax, %r9
    jl vector_loop

scalar_part:
    // Scalar part: j from current r9 to n-2 (i.e., j < n-1)
    cmpq %rbp, %r9
    jge next_row

scalar_loop:
    // Load five values
    vmovsd (%r10,%r9,8), %xmm0        // center
    vmovsd -8(%r10,%r9,8), %xmm1      // left
    vmovsd 8(%r10,%r9,8), %xmm2       // right
    vmovsd (%rbx,%r9,8), %xmm3        // up
    vmovsd (%r12,%r9,8), %xmm4        // down

    // Sum
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0

    // Multiply by 0.2 (use xmm15 low 64 bits)
    vmulsd %xmm15, %xmm0, %xmm0

    // Store
    vmovsd %xmm0, (%r11,%r9,8)

    incq %r9
    cmpq %rbp, %r9
    jl scalar_loop

next_row:
    // Advance row pointers by 8*n bytes (one row)
    // Using LEA with scaled index: base + n*8
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11

    incq %r8
    cmpq %rbp, %r8        // while i < n-1
    jl row_loop

    // Swap source and destination pointers for next half-step
    xchgq %rdx, %rcx

    // Decrement half-step counter and loop
    decq %rdi
    jnz half_step_loop

    // Clean up
    vzeroupper
    popq %rbp
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
