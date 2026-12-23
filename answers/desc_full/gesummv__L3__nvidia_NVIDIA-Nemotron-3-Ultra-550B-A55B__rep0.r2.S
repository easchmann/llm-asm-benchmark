.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
//
// Computes y = alpha * A * x + beta * B * x
// A, B: n x n row-major matrices
// x, y, tmp: vectors of length n (tmp is unused)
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
    movq    %r8,  %r14        // r14 = x base
    movq    %r9,  %r15        // r15 = y base
    // rcx = tmp (unused)
    // xmm0 = alpha, xmm1 = beta (caller-saved, preserved throughout)

    // Precompute row stride in bytes: n * 8
    leaq    (,%rbx,8), %r8    // r8 = n * 8 (row stride in bytes)

    movq    %r12, %r10        // r10 = current row pointer for A
    movq    %r13, %r11        // r11 = current row pointer for B
    xorq    %rdi, %rdi        // rdi = row index i = 0

.loop_rows:
    // Vector accumulators for A*x and B*x
    vxorpd  %ymm2, %ymm2, %ymm2    // sumA (vector)
    vxorpd  %ymm3, %ymm3, %ymm3    // sumB (vector)

    xorq    %rax, %rax        // rax = column index j = 0

.inner_vec:
    cmpq    %rax, %rbx
    jge     .inner_vec_done

    // Check if at least 4 elements remain (j <= n-4)
    leaq    -4(%rbx), %rdx
    cmpq    %rax, %rdx
    jg      .inner_vec_done

    // Load 4 doubles from A row, B row, and x
    vmovupd (%r10,%rax,8), %ymm4      // A[i, j:j+4]
    vmovupd (%r14,%rax,8), %ymm5      // x[j:j+4]

    // Multiply and accumulate for A
    vmulpd  %ymm5, %ymm4, %ymm4       // A * x
    vaddpd  %ymm4, %ymm2, %ymm2       // sumA += A*x

    // Load B row and multiply with x (reuse x in ymm5)
    vmovupd (%r11,%rax,8), %ymm4      // B[i, j:j+4]
    vmulpd  %ymm5, %ymm4, %ymm4       // B * x
    vaddpd  %ymm4, %ymm3, %ymm3       // sumB += B*x

    addq    $4, %rax
    jmp     .inner_vec

.inner_vec_done:
    // Horizontal sum of ymm2 (sumA) into xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       // low 64 bits hold sum of 4 elements

    // Horizontal sum of ymm3 (sumB) into xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3       // low 64 bits hold sum of 4 elements

.inner_scalar:
    cmpq    %rax, %rbx
    jge     .inner_scalar_done

    // Scalar remainder loop
    vmovsd  (%r10,%rax,8), %xmm4      // A[i, j]
    vmovsd  (%r14,%rax,8), %xmm5      // x[j]
    vmulsd  %xmm5, %xmm4, %xmm4       // A * x
    vaddsd  %xmm4, %xmm2, %xmm2       // sumA

    vmovsd  (%r11,%rax,8), %xmm4      // B[i, j]
    vmulsd  %xmm5, %xmm4, %xmm4       // B * x
    vaddsd  %xmm4, %xmm3, %xmm3       // sumB

    incq    %rax
    jmp     .inner_scalar

.inner_scalar_done:
    // Scale by alpha and beta, then add
    vmulsd  %xmm0, %xmm2, %xmm2       // alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm3       // beta * sumB
    vaddsd  %xmm3, %xmm2, %xmm2       // alpha*sumA + beta*sumB

    // Store result to y[i]
    vmovsd  %xmm2, (%r15,%rdi,8)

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
