.section .text
.globl trmm
.type trmm, @function
trmm:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments: m in %rdi, n in %rsi, alpha in %xmm0, A in %rdx, B in %rcx
    movq %rdi, %r8          // m
    movq %rsi, %r9          // n
    movq %rdx, %r10         // A
    movq %rcx, %r11         // B

    // Broadcast alpha to %ymm0
    vbroadcastsd %xmm0, %ymm0

    // Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq %r9, %r13
    andq $-4, %r13          // %r13 = n_vec

    // Compute n8 = n * 8 (keep in %rdi)
    movq %r9, %rdi
    shlq $3, %rdi           // %rdi = n8

    // Compute m8 = m * 8 (keep in %rbp)
    movq %r8, %rax
    shlq $3, %rax
    movq %rax, %rbp         // %rbp = m8

    // Initialize i = 0
    xorq %r12, %r12         // %r12 = i

.loop_i:
    cmpq %r8, %r12
    jge .end_i

    // Compute i*n for B row offset
    imulq %r9, %r12, %r15   // %r15 = i * n

    // Compute A_col_start = A + ((i+1)*m + i)*8
    movq %r12, %rax
    imulq %r8, %rax         // %rax = i * m
    addq %r12, %rax         // %rax = i*m + i
    addq %r8, %rax          // %rax = (i+1)*m + i
    shlq $3, %rax           // *8
    addq %r10, %rax         // %rax = A + ((i+1)*m + i)*8
    movq %rax, %rbx         // %rbx = A_col_start

    // Loop over j_vec from 0 to n_vec-4 step 4
    xorq %r14, %r14         // %r14 = j_vec

.loop_j_vec:
    cmpq %r13, %r14
    jge .end_j_vec

    // Load accumulator from B[i][j_vec] (4 doubles)
    // Address = B + (i*n + j_vec)*8 = %r11 + %r15*8 + %r14*8
    leaq (%r11, %r15, 8), %rax
    leaq (%rax, %r14, 8), %rax
    vmovupd (%rax), %ymm1

    // Compute B_row_ptr for k = i+1: B + ((i+1)*n + j_vec)*8
    // (i+1)*n + j_vec = i*n + n + j_vec = %r15 + %r9 + %r14
    leaq (%r15, %r9), %rax
    leaq (%rax, %r14), %rax
    shlq $3, %rax
    addq %r11, %rax
    movq %rax, %rcx         // %rcx = B_row_ptr

    // Initialize A pointer
    movq %rbx, %rdx         // %rdx = A_col_start

    // Initialize k counter
    movq %r12, %rax
    incq %rax               // %rax = i+1

.loop_k:
    cmpq %r8, %rax
    jge .end_k

    // Load A[k][i] (scalar) and broadcast
    vmovsd (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2

    // Load B[k][j_vec] (4 doubles)
    vmovupd (%rcx), %ymm3

    // Multiply and accumulate
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    // Increment pointers and counter
    addq %rbp, %rdx         // %rbp = m8
    addq %rdi, %rcx         // %rdi = n8
    incq %rax
    jmp .loop_k

.end_k:
    // Multiply accumulator by alpha
    vmulpd %ymm0, %ymm1, %ymm1

    // Store accumulator to B[i][j_vec]
    leaq (%r11, %r15, 8), %rax
    leaq (%rax, %r14, 8), %rax
    vmovupd %ymm1, (%rax)

    // Next j_vec
    addq $4, %r14
    jmp .loop_j_vec

.end_j_vec:
    // Handle remainder columns (j from n_vec to n-1) with scalar code
    movq %r13, %r14         // %r14 = j = n_vec

.scalar_j_loop:
    cmpq %r9, %r14
    jge .end_scalar_j

    // Load B[i][j] (scalar)
    leaq (%r11, %r15, 8), %rax
    leaq (%rax, %r14, 8), %rax
    vmovsd (%rax), %xmm1    // accumulator in %xmm1

    // Compute B_row_ptr for k = i+1: B + ((i+1)*n + j)*8
    leaq (%r15, %r9), %rax
    leaq (%rax, %r14), %rax
    shlq $3, %rax
    addq %r11, %rax
    movq %rax, %rcx         // %rcx = B_row_ptr

    // Initialize A pointer
    movq %rbx, %rdx         // %rdx = A_col_start

    // Initialize k counter
    movq %r12, %rax
    incq %rax               // %rax = i+1

.scalar_k_loop:
    cmpq %r8, %rax
    jge .end_scalar_k

    // Load A[k][i] (scalar)
    vmovsd (%rdx), %xmm2
    // Load B[k][j] (scalar)
    vmovsd (%rcx), %xmm3
    // Multiply and accumulate
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    // Increment pointers and counter
    addq %rbp, %rdx
    addq %rdi, %rcx
    incq %rax
    jmp .scalar_k_loop

.end_scalar_k:
    // Multiply by alpha
    vmulsd %xmm0, %xmm1, %xmm1
    // Store result
    leaq (%r11, %r15, 8), %rax
    leaq (%rax, %r14, 8), %rax
    vmovsd %xmm1, (%rax)

    // Next j
    incq %r14
    jmp .scalar_j_loop

.end_scalar_j:
    // Increment i
    incq %r12
    jmp .loop_i

.end_i:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    retq

.size trmm, .-trmm
