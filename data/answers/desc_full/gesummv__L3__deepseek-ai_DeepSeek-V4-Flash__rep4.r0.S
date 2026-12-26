    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    // Save arguments into callee-saved registers
    mov    %rdi, %r10          // r10 = n
    mov    %rsi, %r11          // r11 = A
    mov    %rdx, %r12          // r12 = B
    mov    %rcx, %r13          // r13 = tmp
    mov    %r8,  %r14          // r14 = x
    mov    %r9,  %r15          // r15 = y
    vmovsd %xmm0, %xmm8        // xmm8 = alpha
    vmovsd %xmm1, %xmm9        // xmm9 = beta

    // Compute n * 8 = bytes per row (for pointer arithmetic)
    imul   $8, %r10, %rax
    mov    %rax, %r9           // r9 = row_stride in bytes

    // For each row i = 0..n-1
    xor    %rbx, %rbx          // rbx = i (row index)
.Lrow_loop:
    // Pointer to A + i*n
    mov    %r11, %rax          // base of A
    imul   %rbx, %r10, %rcx    // offset = i*n (elements, not bytes)
    lea    (%rax, %rcx, 8), %rsi   // rsi = &A[i][0]
    
    // Pointer to B + i*n
    mov    %r12, %rax
    lea    (%rax, %rcx, 8), %rdx   // rdx = &B[i][0]

    // Compute dot product of A[i][*] * x[*]
    vxorpd %ymm0, %ymm0, %ymm0     // zero acc for A dot
    vxorpd %ymm1, %ymm1, %ymm1     // zero acc for B dot

    xor    %rcx, %rcx          // j = 0 (element index)
    // Loop over j, vectorized in chunks of 4
.Ldot_loop:
    cmp    %r10, %rcx
    jge    .Ldot_done

    // If remaining < 4, do scalar tail
    mov    %r10, %rax
    sub    %rcx, %rax
    cmp    $4, %rax
    jl     .Ltail

    // Vector load 4 doubles from A, B, x
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vmovupd (%r14,%rcx,8), %ymm4

    // FMA: acc += A*x ; acc_B += B*x
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm4, %ymm1

    add    $4, %rcx
    jmp    .Ldot_loop

.Ltail:
    // Scalar handling for remaining elements
    vmovsd 0(%rsi,%rcx,8), %xmm2
    vmovsd 0(%rdx,%rcx,8), %xmm3
    vmovsd 0(%r14,%rcx,8), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm0
    vfmadd231sd %xmm3, %xmm4, %xmm1
    inc    %rcx
    cmp    %r10, %rcx
    jl     .Ltail

.Ldot_done:
    // Horizontal sum of ymm0 and ymm1
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm1    // extract high lane
    vaddsd  %xmm0, %xmm1, %xmm0   // scalar sum for A dot

    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vpermilpd $1, %ymm1, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1   // scalar sum for B dot

    // scale: sumA = alpha*sumA ; sumB = beta*sumB
    vmulsd  %xmm8, %xmm0, %xmm0
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0   // result for y[i]

    // store y[i]
    vmovsd  %xmm0, 0(%r15,%rbx,8)

    inc    %rbx
    cmp    %r10, %rbx
    jl     .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size gesummv, .-gesummv
