    .text
    .globl mvt
    .type mvt, @function
mvt:
    // rdi = n
    // rsi = x1
    // rdx = x2
    // rcx = y_1
    // r8 = y_2
    // r9 = A

    testq %rdi, %rdi
    jle .L_epilogue

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          // rbx = n
    movq %rsi, %r12          // r12 = x1
    movq %rdx, %r13          // r13 = x2
    movq %rcx, %r14          // r14 = y_1
    movq %r8,  %r15          // r15 = y_2

    imulq $8, %rbx, %rax     // rax = n * 8
    xorq %r11, %r11          // i = 0

.L_outer_loop:
    // Load x1[i], x2[i] accumulators
    vmovsd (%r12, %r11, 8), %xmm0
    vmovsd (%r13, %r11, 8), %xmm1

    // Phase 1: row pointer &A[i*n]
    imulq %rbx, %r11, %rdx   // rdx = i*n
    leaq (%r9, %rdx, 8), %rsi
    // rsi = A[i*n] ptr

    // Phase 2: column base pointer = &A[i], step = n*8 = rax
    leaq (%r9, %r11, 8), %rdx
    // rdx = A[i] ptr

    // Prepare inner pointers for y_1 and y_2
    movq %r14, %rcx
    movq %r15, %r8

    movq %rbx, %r10          // j counter = n

    cmpq $4, %r10
    jl .L_inner_scalar

.L_inner_vec4:
    // --- Phase 1 (Row) Vectorized ---
    vmovupd (%rsi), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2 // 4 products
    
    // Horizontal add 4 doubles to 1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    // --- Phase 2 (Column) Scalar Unrolled x4 ---
    // j
    vmovsd (%rdx), %xmm2
    vmulsd (%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // j+1
    vmovsd (%rdx, %rax), %xmm2
    vmulsd 8(%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // j+2
    vmovsd (%rdx, %rax, 2), %xmm2
    vmulsd 16(%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // j+3
    // Addr = rdx + 3*rax
    leaq (%rdx, %rax, 2), %r9_temp // We can't use r9, it's A. Use memory? No.
    // Let's just do leaq to a scratch stack slot or reuse rdi (n is no longer needed since we have rbx)
    leaq (%rdx, %rax, 2), %rdi 
    addq %rax, %rdi          // rdx + 3*rax
    vmovsd (%rdi), %xmm2
    vmulsd 24(%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    // Update
    addq $32, %rsi
    addq $32, %rcx
    addq $32, %r8
    leaq (%rdx, %rax, 4), %rdx

    subq $4, %r10
    cmpq $4, %r10
    jge .L_inner_vec4

.L_inner_scalar:
    testq %r10, %r10
    jle .L_process_done

.L_scalar_loop:
    vmovsd (%rsi), %xmm2
    vmulsd (%rcx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%rdx), %xmm2
    vmulsd (%r8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    addq $8, %rsi
    addq $8, %rcx
    addq $8, %r8
    addq %rax, %rdx

    decq %r10
    jnz .L_scalar_loop

.L_process_done:
    vmovsd %xmm0, (%r12, %r11, 8)
    vmovsd %xmm1, (%r13, %r11, 8)

    incq %r11
    cmpq %rbx, %r11
    jl .L_outer_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

.L_epilogue:
    ret
