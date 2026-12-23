.section .text
.global gemver
.type gemver, @function

gemver:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load stack arguments (w, x, y, z) into callee-saved registers.
    // After 6 pushes, original stack args are at 56, 64, 72, 80(%rsp)
    movq    56(%rsp), %r12      // w
    movq    64(%rsp), %r13      // x
    movq    72(%rsp), %r14      // y
    movq    80(%rsp), %r15      // z

    // Save n in RBX
    movq    %rdi, %rbx

    // Save alpha and beta in XMM10, XMM11 using vmovapd (128-bit move)
    vmovapd %xmm0, %xmm10       // alpha
    vmovapd %xmm1, %xmm11       // beta

    // Pointers from registers:
    // RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2

    // Compute row_stride = n * 8 in RBP
    movq    %rbx, %rbp
    salq    $3, %rbp

    // ============================================================
    // Step 1: A += u1*v1^T + u2*v2^T
    // ============================================================
    movq    %rsi, %rax          // row_ptr = A
    xorq    %r10, %r10          // i = 0

.L_step1_outer:
    // Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%rdx,%r10,8), %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vbroadcastsd %xmm0, %ymm0   // ymm0 = u1[i]
    vbroadcastsd %xmm1, %ymm1   // ymm1 = u2[i]

    xorq    %r11, %r11          // j = 0

.L_step1_vec:
    // Vector loop: process 4 columns at a time
    leaq    4(%r11), %rdi       // rdi = j+4 (temporary, preserves RCX)
    cmpq    %rbx, %rdi
    jg      .L_step1_scalar

    // Load v1[j:j+3], v2[j:j+3], A[i*n + j:j+3]
    vmovupd (%rcx,%r11,8), %ymm2    // v1
    vmovupd (%r9,%r11,8), %ymm3     // v2
    vmovupd (%rax,%r11,8), %ymm4    // A row

    // A += u1[i]*v1 + u2[i]*v2
    vfmadd231pd %ymm2, %ymm0, %ymm4
    vfmadd231pd %ymm3, %ymm1, %ymm4

    // Store back
    vmovupd %ymm4, (%rax,%r11,8)

    addq    $4, %r11
    jmp     .L_step1_vec

.L_step1_scalar:
    // Scalar remainder loop
    cmpq    %r11, %rbx
    jle     .L_step1_next_row

    vmovsd  (%rcx,%r11,8), %xmm2
    vmovsd  (%r9,%r11,8), %xmm3
    vmovsd  (%rax,%r11,8), %xmm4

    vfmadd231sd %xmm2, %xmm0, %xmm4
    vfmadd231sd %xmm3, %xmm1, %xmm4

    vmovsd  %xmm4, (%rax,%r11,8)
    incq    %r11
    jmp     .L_step1_scalar

.L_step1_next_row:
    addq    %rbp, %rax          // row_ptr += row_stride
    incq    %r10
    cmpq    %r10, %rbx
    jne     .L_step1_outer

    // ============================================================
    // Step 2: x = x + z + beta * A^T * y
    // ============================================================
    // First: x += z (vectorized)
    xorq    %r10, %r10          // i = 0

.L_step2_xz_vec:
    leaq    4(%r10), %rax
    cmpq    %rbx, %rax
    jg      .L_step2_xz_scalar

    vmovupd (%r13,%r10,8), %ymm0    // x
    vmovupd (%r15,%r10,8), %ymm1    // z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)    // x = x + z

    addq    $4, %r10
    jmp     .L_step2_xz_vec

.L_step2_xz_scalar:
    cmpq    %r10, %rbx
    jle     .L_step2_aty_init

    vmovsd  (%r13,%r10,8), %xmm0
    vmovsd  (%r15,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r10,8)
    incq    %r10
    jmp     .L_step2_xz_scalar

.L_step2_aty_init:
    // Now x += beta * A^T * y
    movq    %rsi, %rax          // row_ptr = A (will point to row j)
    xorq    %r10, %r10          // j = 0

.L_step2_aty_outer:
    // Load y[j], compute beta*y[j], broadcast
    vmovsd  (%r14,%r10,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0        // beta * y[j]
    vbroadcastsd %xmm0, %ymm0           // ymm0 = beta*y[j]

    xorq    %r11, %r11          // i = 0

.L_step2_aty_vec:
    leaq    4(%r11), %rcx
    cmpq    %rbx, %rcx
    jg      .L_step2_aty_scalar

    vmovupd (%r13,%r11,8), %ymm1        // x[i:i+3]
    vmovupd (%rax,%r11,8), %ymm2        // A[j][i:i+3]
    vfmadd231pd %ymm2, %ymm0, %ymm1     // x += beta*y[j] * A[j][i]
    vmovupd %ymm1, (%r13,%r11,8)

    addq    $4, %r11
    jmp     .L_step2_aty_vec

.L_step2_aty_scalar:
    cmpq    %r11, %rbx
    jle     .L_step2_aty_next_row

    vmovsd  (%r13,%r11,8), %xmm1
    vmovsd  (%rax,%r11,8), %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%r13,%r11,8)
    incq    %r11
    jmp     .L_step2_aty_scalar

.L_step2_aty_next_row:
    addq    %rbp, %rax          // next row of A
    incq    %r10
    cmpq    %r10, %rbx
    jne     .L_step2_aty_outer

    // ============================================================
    // Step 3: w = w + alpha * A * x
    // ============================================================
    movq    %rsi, %rax          // row_ptr = A
    xorq    %r10, %r10          // i = 0

.L_step3_outer:
    // Clear vector and scalar accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   // ymm0 = vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3   // xmm3 = scalar accumulator
    xorq    %r11, %r11            // j = 0

.L_step3_vec:
    leaq    4(%r11), %rcx
    cmpq    %rbx, %rcx
    jg      .L_step3_scalar

    vmovupd (%rax,%r11,8), %ymm1    // A[i][j:j+3]
    vmovupd (%r13,%r11,8), %ymm2    // x[j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 // acc += A * x

    addq    $4, %r11
    jmp     .L_step3_vec

.L_step3_scalar:
    cmpq    %r11, %rbx
    jle     .L_step3_reduce

    vmovsd  (%rax,%r11,8), %xmm1
    vmovsd  (%r13,%r11,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm3
    incq    %r11
    jmp     .L_step3_scalar

.L_step3_reduce:
    // Reduce ymm0 (4 doubles) to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm4   // high 128 bits
    vaddpd  %xmm4, %xmm0, %xmm0     // xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     // xmm0 = [sum, sum]

    // Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0

    // Multiply by alpha
    vmulsd  %xmm10, %xmm0, %xmm0

    // w[i] += alpha * dot
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r10,8)

    // Next row
    addq    %rbp, %rax
    incq    %r10
    cmpq    %r10, %rbx
    jne     .L_step3_outer

    // ============================================================
    // Epilogue
    // ============================================================
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
