.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Move arguments to callee-saved registers
    movq    %rdi, %r12        // n
    movq    %rsi, %r13        // A
    movq    %rdx, %r14        // B
    movq    %r8,  %r15        // x
    movq    %r9,  %rbx        // y

    // Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm0, %ymm0     // ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     // ymm1 = beta

    // Precompute number of 4-element chunks
    movq    %r12, %r10
    shrq    $2, %r10              // r10 = n / 4 (n_chunks)

    xorq    %r11, %r11            // i = 0

.loop_i:
    cmpq    %r11, %r12
    jge     .end_loop_i

    // Compute base pointers for row i of A and B
    movq    %r11, %rax
    imulq   %r12, %rax            // rax = i * n
    leaq    (%r13,%rax,8), %rdi   // rdi = A + i*n
    leaq    (%r14,%rax,8), %rsi   // rsi = B + i*n

    // Zero accumulators for A*x and B*x
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax            // chunk index = 0

.loop_j:
    cmpq    %rax, %r10
    jge     .end_loop_j

    // Load 4 elements from x, A_row, B_row
    vmovupd (%r15,%rax,32), %ymm4 // x[chunk*4]
    vmovupd (%rdi,%rax,32), %ymm5 // A_row[chunk*4]
    vmovupd (%rsi,%rax,32), %ymm6 // B_row[chunk*4]

    // Multiply and accumulate
    vmulpd  %ymm4, %ymm5, %ymm5   // ymm5 = A * x
    vaddpd  %ymm5, %ymm2, %ymm2   // accA += A*x
    vmulpd  %ymm4, %ymm6, %ymm6   // ymm6 = B * x
    vaddpd  %ymm6, %ymm3, %ymm3   // accB += B*x

    incq    %rax
    jmp     .loop_j

.end_loop_j:
    // Scale by alpha and beta, then combine
    vmulpd  %ymm0, %ymm2, %ymm2   // accA *= alpha
    vmulpd  %ymm1, %ymm3, %ymm3   // accB *= beta
    vaddpd  %ymm3, %ymm2, %ymm2   // acc = alpha*A*x + beta*B*x

    // Horizontal sum of the 4 doubles in ymm2
    vextractf128 $1, %ymm2, %xmm3 // high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2   // add high to low
    vhaddpd %xmm2, %xmm2, %xmm2   // horizontal add within low 128
    vmovsd  %xmm2, %xmm4          // xmm4 = sum (low 64 bits)

    // Handle remainder elements (n % 4)
    movq    %r10, %rcx
    shlq    $2, %rcx              // rcx = n_chunks * 4
    movq    %r12, %rax
    subq    %rcx, %rax            // rax = remainder count
    testq   %rax, %rax
    jz      .rem_done

.rem_loop:
    // Load scalar elements
    vmovsd  (%r15,%rcx,8), %xmm5  // x[j]
    vmovsd  (%rdi,%rcx,8), %xmm6  // A_row[j]
    vmovsd  (%rsi,%rcx,8), %xmm7  // B_row[j]

    // alpha * A * x
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    // beta * B * x
    vmulsd  %xmm1, %xmm7, %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    // sum and accumulate
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    incq    %rcx
    decq    %rax
    jnz     .rem_loop

.rem_done:
    // Store result y[i]
    vmovsd  %xmm4, (%rbx,%r11,8)

    incq    %r11
    jmp     .loop_i

.end_loop_i:
    // Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
