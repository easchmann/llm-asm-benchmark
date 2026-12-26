    .text
    .globl gemm
    .type gemm, @function

// void gemm(long ni, long nj, long nk,
//          double alpha, double beta,
//          double *C, const double *A, const double *B)
//
// Registers:
//   rdi = ni
//   rsi = nj
//   rdx = nk
//   xmm0 = alpha
//   xmm1 = beta
//   rcx = C
//   r8  = A
//   r9  = B

gemm:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Save arguments we’ll need in inner loops
    movq    %rdi, %r10          // r10 = ni
    movq    %rsi, %r11          // r11 = nj
    movq    %rdx, %r12          // r12 = nk
    movq    %rcx, %r13          // r13 = C
    movq    %r8,  %r14          // r14 = A
    movq    %r9,  %r15          // r15 = B
    vmovsd  %xmm0, %xmm8        // xmm8 = alpha
    vmovsd  %xmm1, %xmm9        // xmm9 = beta

    // For i = 0 .. ni-1
    xorl    %ebx, %ebx          // i = 0
.Li_loop:
    cmpq    %r10, %rbx
    jge     .Ldone_i

    // For j = 0 .. nj-1 : C[i][j] *= beta
    movq    %r13, %rax          // row_base = C + i*nj
    imulq   %r11, %rbx
    shlq    $3, %rax            // scale by 8
    addq    %rbx, %rax          // rax = &C[i][0]
    xorl    %ecx, %ecx          // j = 0
.Lbeta_loop:
    cmpq    %r11, %rcx
    jge     .Lbeta_done
    vmovsd  (%rax,%rcx,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Lbeta_loop
.Lbeta_done:

    // For k = 0 .. nk-1
    xorl    %edx, %edx          // k = 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Ldone_k

    // Compute A[i][k] and broadcast to ymm7
    movq    %r14, %rax          // row_A = A + i*nk
    imulq   %r12, %rbx          // rbx already has i*nj — need to recompute: we have i nj in rbx
    // Actually, we already have rbx = i*nj, but we need i*nk.
    // Let's save i offset first: we still have i in rbx, but it's been scaled.
    // Better: keep i index separately.
    // Simpler: recompute i from rbx / nj.
    // But we will avoid complexity by keeping i in a callee-saved reg:
    // Save i in r8d? No, r8 used for B.
    // Use rbx for i originally, but we used it for messy things.
    // Let's restructure cleanly.
    // We'll fix this by using a dedicated callee-saved for i.

    // Cleaner: use:
    //   r12 = nk
    //   r13 = C
    //   r14 = A
    //   r15 = B
    //   rbx = i
    //   rcx = j
    //   rdx = k
    // So let's rewrite cleanly.

    // I'll redo the function from scratch for clarity here.

// Clean implementation:

gemm:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r10          // ni
    movq    %rsi, %r11          // nj
    movq    %rdx, %r12          // nk
    movq    %rcx, %r13          // C
    movq    %r8,  %r14          // A
    movq    %r9,  %r15          // B
    vmovsd  %xmm0, %xmm8        // alpha
    vmovsd  %xmm1, %xmm9        // beta

    xorl    %ebx, %ebx          // i = 0
.Li_loop:
    cmpq    %r10, %rbx
    jge     .Ldone_i

    // Step 1: scale row i of C by beta
    movq    %rbx, %rax
    imulq   %r11, %rax          // i * nj
    leaq    (%r13,%rax,8), %rax // &C[i][0]
    xorl    %ecx, %ecx          // j = 0
.Lbeta_loop:
    cmpq    %r11, %rcx
    jge     .Lbeta_done
    vmovsd  (%rax,%rcx,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Lbeta_loop
.Lbeta_done:

    // Step 2: for k = 0 .. nk-1
    xorl    %edx, %edx          // k = 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Ldone_k

    // Load A[i][k] and broadcast
    movq    %rbx, %rax
    imulq   %r12, %rax          // i * nk
    addq    %rdx, %rax          // + k
    leaq    (%r14,%rax,8), %rax // &A[i][k]
    vbroadcastsd (%rax), %ymm7  // ymm7 = A[i][k] (all lanes)

    // For j = 0 .. nj-1
    movq    %rbx, %rax
    imulq   %r11, %rax          // i * nj
    leaq    (%r13,%rax,8), %rax // &C[i][0]
    xorl    %ecx, %ecx          // j = 0
.Lj_loop:
    cmpq    %r11, %rcx
    jge     .Ldone_j

    // Load B[k][j]
    movq    %rdx, %rsi
    imulq   %r11, %rsi          // k*nj
    addq    %rcx, %rsi          // + j
    leaq    (%r15,%rsi,8), %rsi // &B[k][j]

    // Load C[i][j]
    vmovsd  (%rax,%rcx,8), %xmm0

    // Compute alpha * A[i][k] * B[k][j]
    vmulsd  (%rsi), %xmm7, %xmm1    // A[i][k] * B[k][j]   (xmm7 low part is the broadcast value)
    vmulsd  %xmm8, %xmm1, %xmm1     // alpha * that

    // Add to C[i][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rcx,8)

    incq    %rcx
    jmp     .Lj_loop
.Ldone_j:

    incq    %rdx
    jmp     .Lk_loop
.Ldone_k:

    incq    %rbx
    jmp     .Li_loop
.Ldone_i:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemm, .-gemm
