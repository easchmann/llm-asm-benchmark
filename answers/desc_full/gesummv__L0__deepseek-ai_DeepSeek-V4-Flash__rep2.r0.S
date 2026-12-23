    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
//
// rdi = n
// xmm0 = alpha
// xmm1 = beta
// rsi = A
// rdx = B
// rcx = tmp
// r8  = x
// r9  = y

gesummv:
    // Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // Move arguments to registers we can freely modify
    mov %rdi, %rbp          // n
    mov %rsi, %r12          // A
    mov %rdx, %r13          // B
    mov %rcx, %r14          // tmp
    mov %r8,  %r15          // x
    mov %r9,  %rbx          // y

    // Keep alpha and beta in xmm13, xmm14 for the final update
    vmovapd %xmm0, %xmm13
    vmovapd %xmm1, %xmm14

    // Loop index i from 0 to n-1
    xor %rax, %rax          // i = 0

.Louter:
    cmp %rbp, %rax
    jge .Ldone

    // tmp[i] = 0.0; y[i] = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r14, %rax, 8)
    vmovsd %xmm0, (%rbx, %rax, 8)

    // Initialize inner loop
    // Use two accumulators: xmm8 for tmp, xmm9 for y
    vxorpd %xmm8, %xmm8, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9

    // j = 0
    xor %rcx, %rcx

    // Compute row offset = i * n
    mov %rax, %rdx
    imul %rbp, %rdx         // rdx = i * n

.Linner:
    cmp %rbp, %rcx
    jge .Linner_done

    // Load A[i*n + j] and B[i*n + j]
    mov %rdx, %r10
    add %rcx, %r10          // r10 = i*n + j
    vmovsd (%r12, %r10, 8), %xmm1   // A val
    vmovsd (%r13, %r10, 8), %xmm2   // B val

    // Load x[j]
    vmovsd (%r15, %rcx, 8), %xmm3

    // tmp[i] += A * x[j]
    vmulsd %xmm1, %xmm3, %xmm4
    vaddsd %xmm4, %xmm8, %xmm8

    // y[i] += B * x[j]
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm5, %xmm9, %xmm9

    inc %rcx
    jmp .Linner

.Linner_done:
    // y[i] = alpha * tmp[i] + beta * y[i]
    // tmp[i] is in xmm8, y[i] in xmm9
    vmulsd %xmm13, %xmm8, %xmm10
    vmulsd %xmm14, %xmm9, %xmm11
    vaddsd %xmm10, %xmm11, %xmm0

    // Store tmp[i]
    vmovsd %xmm8, (%r14, %rax, 8)

    // Store y[i]
    vmovsd %xmm0, (%rbx, %rax, 8)

    inc %rax
    jmp .Louter

.Ldone:
    // Restore callee-saved registers
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gesummv, .-gesummv
