    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Copy arguments to safe registers
    movq %rdi, %r11          // n
    movq %rsi, %r12          // A
    movq %rdx, %r13          // B
    // x is in %r8, y in %r9, alpha in %xmm0, beta in %xmm1

    // Compute row stride in bytes: n * 8
    movq %r11, %rax
    shlq $3, %rax            // rax = n * 8
    movq %rax, %r14

    // Compute n_aligned = n - (n % 4)
    movq %r11, %rbp
    movq %r11, %rcx
    andq $3, %rcx            // rcx = n % 4
    subq %rcx, %rbp          // rbp = n_aligned

    xorq %r10, %r10          // i = 0

.row_loop:
    cmpq %r10, %r11
    jge .done

    // Initialize scalar accumulators for this row
    vxorpd %xmm14, %xmm14, %xmm14   // sumA = 0
    vxorpd %xmm15, %xmm15, %xmm15   // sumB = 0

    // Initialize vector accumulators
    vxorpd %ymm6, %ymm6, %ymm6      // vecA = 0
    vxorpd %ymm7, %ymm7, %ymm7      // vecB = 0

    xorq %r15, %r15          // j = 0

    // If n_aligned == 0, skip vector loop
    testq %rbp, %rbp
    jz .vec_done

.vec_loop:
    // Load x[j..j+3]
    vmovupd %ymm8, (%r8,%r15,8)
    // Load A_row[j..j+3]
    vmovupd %ymm9, (%r12,%r15,8)
    // Load B_row[j..j+3]
    vmovupd %ymm10, (%r13,%r15,8)

    // Accumulate A * x
    vmulpd %ymm8, %ymm9, %ymm9      // ymm9 = A_row * x
    vaddpd %ymm9, %ymm6, %ymm6      // vecA += ymm9

    // Accumulate B * x
    vmulpd %ymm8, %ymm10, %ymm10    // ymm10 = B_row * x
    vaddpd %ymm10, %ymm7, %ymm7     // vecB += ymm10

    addq $4, %r15
    cmpq %rbp, %r15
    jl .vec_loop

.vec_done:
    // Reduce vecA (ymm6) to scalar and add to sumA (xmm14)
    vextractf128 $1, %ymm6, %xmm2   // xmm2 = upper 128 bits
    vaddpd %xmm2, %xmm6, %xmm2      // xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     // xmm2[0] = sum of all 4
    vaddsd %xmm2, %xmm14, %xmm14    // sumA += xmm2[0]

    // Reduce vecB (ymm7) to scalar and add to sumB (xmm15)
    vextractf128 $1, %ymm7, %xmm3
    vaddpd %xmm3, %xmm7, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm15, %xmm15

    // Tail loop for remaining elements
    movq %rbp, %r15          // start at n_aligned
.tail_loop:
    cmpq %r11, %r15
    jge .tail_done

    // Load x[j]
    vmovsd (%r8,%r15,8), %xmm2
    // A[j] * x[j]
    vmovsd (%r12,%r15,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm14, %xmm14
    // B[j] * x[j]
    vmovsd (%r13,%r15,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm15, %xmm15

    incq %r15
    jmp .tail_loop

.tail_done:
    // Compute y[i] = alpha * sumA + beta * sumB
    vmovsd %xmm14, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2      // alpha * sumA
    vmovsd %xmm15, %xmm3
    vmulsd %xmm1, %xmm3, %xmm3      // beta * sumB
    vaddsd %xmm3, %xmm2, %xmm2      // result
    vmovsd %xmm2, (%r9,%r10,8)      // store to y[i]

    // Advance row pointers
    addq %r14, %r12
    addq %r14, %r13

    incq %r10
    jmp .row_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gesummv, .-gesummv
