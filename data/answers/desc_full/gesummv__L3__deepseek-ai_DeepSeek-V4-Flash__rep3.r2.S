    .text
    .globl  gesummv
    .type   gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
//
// rdi = n, xmm0 = alpha, xmm1 = beta
// rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
//
// We compute y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
// using scalar loops.

gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp

    movq    %rdi, %rbp             // n
    movsd   %xmm0, %xmm10          // alpha (callee-saved in xmm register)
    movsd   %xmm1, %xmm11          // beta

    xorl    %r12d, %r12d           // i = 0

.Lrow_loop:
    cmpq    %rbp, %r12
    jge     .Ldone

    // row offset = i*n
    movq    %r12, %r13
    imulq   %rbp, %r13             // r13 = i * n

    // Row pointers
    leaq    (%rsi,%r13,8), %r14    // A row i
    leaq    (%rdx,%r13,8), %r15    // B row i

    // Accumulators as scalars in xmm12 and xmm13
    xorpd   %xmm12, %xmm12         // sumA = 0.0
    xorpd   %xmm13, %xmm13         // sumB = 0.0

    xorl    %ebx, %ebx             // j = 0

.Lcol_loop:
    cmpq    %rbp, %rbx
    jge     .Lcol_done

    // load x[j]
    movsd   (%r8,%rbx,8), %xmm2
    // load A[i,j]
    movsd   (%r14,%rbx,8), %xmm3
    // load B[i,j]
    movsd   (%r15,%rbx,8), %xmm4

    // accumulate A[i,j] * x[j]
    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm12, %xmm12

    // accumulate B[i,j] * x[j]
    vmulsd  %xmm4, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm13, %xmm13

    incq    %rbx
    jmp     .Lcol_loop

.Lcol_done:
    // sum = alpha * sumA + beta * sumB
    vmulsd  %xmm12, %xmm10, %xmm7   // alpha * sumA
    vmulsd  %xmm13, %xmm11, %xmm8   // beta * sumB
    vaddsd  %xmm7, %xmm8, %xmm7     // result

    // store y[i]
    movq    %r12, %rax
    movsd   %xmm7, (%r9,%rax,8)

    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size   gesummv, .-gesummv
