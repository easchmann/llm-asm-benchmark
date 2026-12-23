    .text
    .globl syrk
    .type syrk, @function

/*
    void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    Only lower triangle (j <= i) of C is updated.
*/
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save arguments in callee-saved registers
    movq    %rdi, %r12          // r12 = n
    movq    %rsi, %r13          // r13 = m
    movq    %rdx, %r14          // r14 = C
    movq    %rcx, %r15          // r15 = A

    // Keep alpha and beta in xmm14, xmm15 (caller-saved, but we don't call anyone)
    vmovsd  %xmm0, %xmm14
    vmovsd  %xmm1, %xmm15

    // i = 0
    xorl    %ebx, %ebx

.Lrow_loop:
    cmpq    %r12, %rbx          // i < n ?
    jge     .Lfinish

    // j = 0
    xorl    %ecx, %ecx

.Lcol_loop:
    cmpq    %rbx, %rcx          // j <= i ?
    jg      .Lcol_next

    // Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %xmm2, %xmm2, %xmm2 // dot = 0.0
    xorl    %edx, %edx          // k = 0

.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Lk_done

    // address of A[i][k]
    movq    %rbx, %rax          // i
    imulq   %r13, %rax          // i * m
    addq    %rdx, %rax          // + k
    leaq    (%r15,%rax,8), %r8
    vmovsd  (%r8), %xmm3        // A[i][k]

    // address of A[j][k]
    movq    %rcx, %rax          // j
    imulq   %r13, %rax          // j * m
    addq    %rdx, %rax          // + k
    leaq    (%r15,%rax,8), %r8
    vmovsd  (%r8), %xmm4        // A[j][k]

    vmulsd  %xmm3, %xmm4, %xmm3 // A[i][k] * A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2 // dot += ...

    incq    %rdx
    jmp     .Lk_loop

.Lk_done:
    // C[i][j] = alpha * dot + beta * C[i][j]
    // address of C[i][j]
    movq    %rbx, %rax          // i
    imulq   %r12, %rax          // i * n
    addq    %rcx, %rax          // + j
    leaq    (%r14,%rax,8), %r8

    vmovsd  (%r8), %xmm5        // old C[i][j]
    vmulsd  %xmm15, %xmm5, %xmm5 // beta * C[i][j]
    vmulsd  %xmm14, %xmm2, %xmm2 // alpha * dot
    vaddsd  %xmm2, %xmm5, %xmm5 // result
    vmovsd  %xmm5, (%r8)        // store back

.Lcol_next:
    incq    %rcx
    jmp     .Lcol_loop

.Lcol_done:
    incq    %rbx
    jmp     .Lrow_loop

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
