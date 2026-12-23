.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
// Argument mapping:
//   rdi = n, xmm0 = alpha, xmm1 = beta,
//   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers where needed
    movq %rdi, %r12        // n
    movq %rsi, %r14        // A (current row pointer)
    movq %rdx, %r15        // B (current row pointer)
    movq %rcx, %rbx        // tmp pointer
    movq %r9, %rbp         // y pointer
    // x remains in %r8

    xorl %r13d, %r13d      // i = 0

.Louter:
    cmpq %r12, %r13        // i < n?
    jge .Ldone

    // Initialize accumulators for row i
    xorpd %xmm2, %xmm2     // tmp_acc = 0.0
    xorpd %xmm3, %xmm3     // y_acc = 0.0
    xorl %r10d, %r10d      // j = 0

.Linner:
    cmpq %r12, %r10        // j < n?
    jge .Linner_done

    // Load x[j]
    movsd (%r8,%r10,8), %xmm4

    // tmp_acc += A[i*n+j] * x[j]
    movsd (%r14,%r10,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2

    // y_acc += B[i*n+j] * x[j]
    movsd (%r15,%r10,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3

    incq %r10
    jmp .Linner

.Linner_done:
    // tmp[i] = tmp_acc (scratch, but stored for fidelity)
    movsd %xmm2, (%rbx)

    // y[i] = alpha * tmp_acc + beta * y_acc
    mulsd %xmm0, %xmm2     // alpha * tmp_acc
    mulsd %xmm1, %xmm3     // beta * y_acc
    addsd %xmm3, %xmm2     // sum
    movsd %xmm2, (%rbp)    // store y[i]

    // Advance row pointers by n*8 bytes
    movq %r12, %r11
    shlq $3, %r11          // n * 8
    addq %r11, %r14        // A_row += n
    addq %r11, %r15        // B_row += n

    // Advance tmp and y pointers by one element
    addq $8, %rbx
    addq $8, %rbp

    incq %r13              // i++
    jmp .Louter

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
