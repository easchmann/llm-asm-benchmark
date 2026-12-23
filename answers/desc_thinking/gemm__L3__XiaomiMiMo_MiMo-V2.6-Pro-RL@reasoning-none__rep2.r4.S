// gemm.S
// C(i,j) = alpha * sum_k A(i,k)*B(k,j) + beta * C(i,j)
// Row-major. ni, nj, nk >= 1.
// System V AMD64 ABI:
//   rdi = ni
//   rsi = nj
//   rdx = nk
//   xmm0 = alpha
//   xmm1 = beta
//   rcx = C
//   r8  = A
//   r9  = B

.globl gemm
.text

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Local storage: [rsp+0]=alpha, [rsp+8]=beta
    subq    $16, %rsp
    vmovsd  %xmm0, 0(%rsp)     // alpha
    vmovsd  %xmm1, 8(%rsp)     // beta

    // Register plan:
    // r15 = ni
    // r14 = nj
    // r13 = nk
    // r12 = C (row-major base)
    // r11 = A (base)
    // rbp = B (base)

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %r11
    movq    %r9,  %rbp

    // Broadcast alpha/beta scalar (kept in xmm registers on stack as needed)
    xorq    %r10, %r10         // r10 = i = 0

.Lloop_i:
    cmpq    %r15, %r10
    jge     .Ldone

    // A_row = A + i*nk  (bytes: i*nk*8)
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %rdi   // rdi = A_row pointer

    // C_row = C + i*nj
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %rsi   // rsi = C_row pointer (bit7 = rk8 = 1)

    xorq    %r8, %r8              // r8 = j = 0

.Lloop_j:
    cmpq    %r14, %r8
    jge     .Lnext_i

    // acc = 0 (xmm1)
    vxorpd  %xmm1, %xmm1, %xmm1

    // k-loop: dot product A_row*k w.r.t B[k][j]. B[k][j] = B + (k*nj + j)*8.
    // We update B pointer by nj*8 per k iteration.

    // B_ptr = B + j*8  (start at k=0)
    movq    %r8, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax), %r9      // r9 = B_ptr

    movq    %rdi, %rcx            // rcx = A_ptr (row pointer)
    movq    %r13, %rdx            // rdx = nk (loop counter)

.Lloop_k:
    vmovsd  (%rcx), %xmm2         // A[i][k]
    vfmadd231sd (%r9), %xmm2, %xmm1
    addq    $8, %rcx              // A_ptr += 8
    leaq    (%r9,%r14,8), %r9     // B_ptr += nj*8 (advance to next row of B, same column j)
    decq    %rdx
    jnz     .Lloop_k

    // acc = alpha * acc (xmm1)
    vmovsd  0(%rsp), %xmm4        // alpha
    vmulsd  %xmm1, %xmm4, %xmm1

    // Load C[i][j], scale by beta and add acc
    vmovsd  8(%rsp), %xmm5        // beta
    vmulsd  (%rsi,%r8,8), %xmm5, %xmm3  // beta * C[i][j]
    vaddsd  %xmm3, %xmm1, %xmm6        // alpha*acc + beta*C
    vmovsd  %xmm6, (%rsi,%r8,8)

    incq    %r8
    jmp     .Lloop_j

.Lnext_i:
    incq    %r10
    jmp     .Lloop_i

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
