#include <sys/asm.h>

.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
//
// Computes y = alpha * A * x + beta * B * x
// A, B: n x n row-major matrices
// x, y, tmp: vectors of length n (tmp is unused in this implementation)
// Uses AVX2 (256-bit) for double precision (4 doubles per vector)

gesummv:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Argument registers (System V AMD64 ABI):
    // rdi = n, xmm0 = alpha, xmm1 = beta
    // rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %rbx        // rbx = n (callee-saved)
    movq    %rsi, %r12        // r12 = A base
    movq    %rdx, %r13        // r13 = B base
    movq    %rcx, %r14        // r14 = tmp base (unused)
    movq    %r8,  %r15        // r15 = x base
    // r9 = y base (keep in r9)

    // Precompute row stride in bytes: n * 8
    leaq    (%rbx,%rbx,3), %r8    // r8 = n * 8 (since 8*4? Wait: n*8 = n*8. lea (rbx, rbx, 3) = rbx + 3*rbx = 4*rbx. That's n*4, not n*8. Need n*8.
    // Correct: leaq (,%rbx,8), %r8
    leaq    (,%rbx,8), %r8        // r8 = n * 8 (row stride in bytes)

    movq    %r12, %r10        // r10 = current row pointer for A
    movq    %r13, %r11        // r11 = current row pointer for B
    xorq    %rdi, %rdi        // rdi = row index i = 0

.loop_rows:
    // Vector accumulators for A*x and B*x
    vxorpd  %ymm2, %ymm2, %ymm2    // sumA (vector)
    vxorpd  %ymm3, %ymm3, %ymm3    // sumB (vector)
    // Scalar accumulators for remainder
    vxorpd  %xmm6, %xmm6, %xmm6    // sumA (scalar)
    vxorpd  %xmm7, %xmm7, %xmm7    // sumB (scalar)

    xorq    %rax, %rax        // rax = column index j = 0

.inner_vec:
    cmpq    %rax, %rbx
    jge     .inner_vec_done

    // Check if at least 4 elements remain
    leaq    -4(%rbx), %rdx
    cmpq    %rax, %rdx
    jg      .inner_scalar

    // Load 4 doubles from A row, B row, and x
    vmovupd (%r10,%rax,8), %ymm4      // A[i, j:j+4]
    vmovupd (%r11,%rax,8), %ymm5      // B[i, j:j+4]
    vmovupd (%r15,%rax,8), %ymm6      // x[j:j+4]

    // Multiply and accumulate
    vmulpd  %ymm6, %ymm4, %ymm4       // A * x
    vmulpd  %ymm6, %ymm5, %ymm5       // B * x
    vaddpd  %ymm4, %ymm2, %ymm2       // sumA += A*x
    vaddpd  %ymm5, %ymm3, %ymm3       // sumB += B*x

    addq    $4, %rax
    jmp     .inner_vec

.inner_vec_done:
    // Horizontal sum of ymm2 (sumA) into xmm6
    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    // Horizontal sum of ymm3 (sumB) into xmm7
    vextractf128 $1, %ymm3, %xmm8
    vaddpd  %xmm8, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7

.inner_scalar:
    cmpq    %rax, %rbx
    jge     .inner_scalar_done

    // Scalar remainder loop
    vmovsd  (%r10,%rax,8), %xmm8      // A[i, j]
    vmovsd  (%r11,%rax,8), %xmm9      // B[i, j]
    vmovsd  (%r15,%rax,8), %xmm10     // x[j]

    vmulsd  %xmm10, %xmm8, %xmm8      // A * x
    vmulsd  %xmm10, %xmm9, %xmm9      // B * x
    vaddsd  %xmm8, %xmm6, %xmm6       // sumA
    vaddsd  %xmm9, %xmm7, %xmm7       // sumB

    incq    %rax
    jmp     .inner_scalar

.inner_scalar_done:
    // Scale by alpha and beta, then add
    vmulsd  %xmm0, %xmm6, %xmm6       // alpha * sumA
    vmulsd  %xmm1, %xmm7, %xmm7       // beta * sumB
    vaddsd  %xmm7, %xmm6, %xmm6       // alpha*sumA + beta*sumB

    // Store result to y[i]
    vmovsd  %xmm6, (%r9,%rdi,8)

    // Advance to next row
    addq    %r8, %r10                 // A_row += row_stride
    addq    %r8, %r11                 // B_row += row_stride
    incq    %rdi
    cmpq    %rdi, %rbx
    jl      .loop_rows

    // Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
