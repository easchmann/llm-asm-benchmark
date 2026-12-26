.section .text
.global syrk
.type syrk, @function

syrk:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Move arguments to callee-saved registers
    // n -> R12, m -> R13, C -> R14, A -> R15
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    // Broadcast alpha (xmm0) and beta (xmm1) to YMM registers
    vbroadcastsd    %xmm0, %ymm0      // ymm0 = alpha (4 copies)
    vbroadcastsd    %xmm1, %ymm1      // ymm1 = beta  (4 copies)

    // Compute strides in bytes
    // stride_C = n * 8 (bytes per row of C)
    // stride_A = m * 8 (bytes per row of A)
    leaq    (%r12,%r12,2), %r8       // r8 = n * 3
    leaq    (%r13,%r13,2), %r9       // r9 = m * 3
    salq    $3, %r8                   // r8 = n * 24 -> wait, need n*8
    salq    $3, %r9                   // r9 = m * 24 -> need m*8
    // Actually: n*8 = n*2^3, so shift by 3
    // Let's redo: r8 = n, r9 = m
    movq    %r12, %r8
    movq    %r13, %r9
    salq    $3, %r8                   // r8 = n * 8 (stride_C)
    salq    $3, %r9                   // r9 = m * 8 (stride_A)

    // Initialize row pointers
    // RDI = C_row_ptr = C + i * stride_C (starts at C)
    // RSI = A_row_ptr_i = A + i * stride_A (starts at A)
    movq    %r14, %rdi                // C_row_ptr
    movq    %r15, %rsi                // A_row_ptr_i
    xorq    %rbx, %rbx                // i = 0

    // Outer loop over i
.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_end_i_loop

    // --- 1. Scale lower triangle of C[i] by beta ---
    // Length = i+1 elements (j = 0 .. i)
    leaq    1(%rbx), %r10             // r10 = i+1 (element count)
    movq    %r10, %r11
    shrq    $2, %r10                  // r10 = (i+1)/4 (vector count)
    andq    $3, %r11                  // r11 = (i+1)%4 (remainder count)
    movq    %rdi, %rax                // rax = current pointer = C_row_ptr

.L_vector_scale_loop:
    testq   %r10, %r10
    jz      .L_scale_remainder
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    decq    %r10
    jnz     .L_vector_scale_loop

.L_scale_remainder:
    testq   %r11, %r11
    jz      .L_scale_done
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .L_scale_remainder

.L_scale_done:
    // --- 2. Update C[i, j] for j = 0 .. i ---
    // R10 = A_row_ptr_j (starts at base A for j=0)
    // R11 = C_element_ptr (starts at C_row_ptr for j=0)
    // RAX = j counter
    movq    %r15, %r10                // A_row_ptr_j = base_A
    movq    %rdi, %r11                // C_element_ptr = C_row_ptr
    xorq    %rax, %rax                // j = 0

.L_j_loop:
    // Compute dot product of A_row_i (RSI) and A_row_j (R10) over k=0..m-1
    vxorpd  %ymm2, %ymm2, %ymm2       // clear accumulator
    xorq    %rcx, %rcx                // byte offset k*8
    movq    %r13, %rdx
    shrq    $2, %rdx                  // rdx = m/4 (vector count)

.L_k_vector_loop:
    testq   %rdx, %rdx
    jz      .L_k_remainder
    vmovupd (%rsi,%rcx), %ymm3
    vmovupd (%r10,%rcx), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rcx
    decq    %rdx
    jnz     .L_k_vector_loop

.L_k_remainder:
    movq    %r13, %rdx
    andq    $3, %rdx                  // rdx = m%4 (remainder count)
    testq   %rdx, %rdx
    jz      .L_dot_done

.L_k_scalar_loop:
    vmovsd  (%rsi,%rcx), %xmm3
    vmovsd  (%r10,%rcx), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2       // accumulate in low 64 bits of xmm2
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_k_scalar_loop

.L_dot_done:
    // Horizontal sum of ymm2 -> scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    // Multiply by alpha
    vmulsd  %xmm0, %xmm2, %xmm2
    // Load C[i,j], add, store
    vmovsd  (%r11), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11)

    // Advance to next j
    addq    %r9, %r10                 // A_row_ptr_j += stride_A
    addq    $8, %r11                  // C_element_ptr += 8
    incq    %rax
    cmpq    %rbx, %rax
    jle     .L_j_loop                 // while j <= i

    // --- 3. Advance row pointers for next i ---
    addq    %r8, %rdi                 // C_row_ptr += stride_C
    addq    %r9, %rsi                 // A_row_ptr_i += stride_A
    incq    %rbx
    jmp     .L_i_loop

.L_end_i_loop:
    // Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
