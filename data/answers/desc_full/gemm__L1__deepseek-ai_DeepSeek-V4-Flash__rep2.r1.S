    .text
    .globl gemm
    .type gemm, @function

// void gemm(long ni, long nj, long nk,
//           double alpha, double beta,
//           double *C, const double *A, const double *B)
//
// rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
// rcx=C, r8=A, r9=B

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

    // Load A[i][k] and broadcast to low double of ymm7
    movq    %rbx, %rax
    imulq   %r12, %rax          // i * nk
    addq    %rdx, %rax          // + k
    leaq    (%r14,%rax,8), %rax // &A[i][k]
    vmovsd  (%rax), %xmm7       // load double
    vbroadcastsd %xmm7, %ymm7   // broadcast to all lanes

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
    vmulsd  (%rsi), %xmm7, %xmm1    // A[i][k] * B[k][j]  (low lane of ymm7)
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
