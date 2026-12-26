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
// using scalar loops with AVX2 broadcasting for simplicity.

gesummv:
    // Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp               // align stack to 16

    movq    %rdi, %rbp             // n
    vbroadcastsd %xmm0, %ymm8      // alpha
    vbroadcastsd %xmm1, %ymm9      // beta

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

    // Accumulators
    vxorpd  %ymm10, %ymm10, %ymm10 // sumA
    vxorpd  %ymm11, %ymm11, %ymm11 // sumB

    xorl    %ebx, %ebx             // j = 0

.Lcol_loop:
    cmpq    %rbp, %rbx
    jge     .Lcol_done

    // x[j] broadcast
    movsd   (%r8,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    // A[i,j] broadcast
    movsd   (%r14,%rbx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    // B[i,j] broadcast
    movsd   (%r15,%rbx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    // Products
    vmulpd  %ymm3, %ymm2, %ymm5    // A*x
    vmulpd  %ymm4, %ymm2, %ymm6    // B*x

    vaddpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm6, %ymm11, %ymm11

    incq    %rbx
    jmp     .Lcol_loop

.Lcol_done:
    // Reduce sumA
    vextractf128 $1, %ymm10, %xmm5
    vaddpd  %xmm10, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     // xmm5[0] = sumA

    // Reduce sumB
    vextractf128 $1, %ymm11, %xmm6
    vaddpd  %xmm11, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6     // xmm6[0] = sumB

    // Combine: alpha*sumA + beta*sumB
    vmulsd  %xmm5, %xmm8, %xmm7     // alpha * sumA
    vmulsd  %xmm6, %xmm9, %xmm6     // beta * sumB
    vaddsd  %xmm7, %xmm6, %xmm7     // result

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
