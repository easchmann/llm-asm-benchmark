    .text
    .globl  gesummv
    .type   gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B,
//              double *tmp, const double *x, double *y)
//
// rdi = n, xmm0 = alpha, xmm1 = beta
// rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
//
// We compute:
//   y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
// using tmp to hold (A*x)[i] before combining.

gesummv:
    // Save callee-saved registers we will use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp           // align stack to 16 (pushed 6 regs + return addr = 56 -> add 8)

    // n in rdi, alpha in xmm0, beta in xmm1
    // move n to rbp for loop bound
    movq    %rdi, %rbp

    // Broadcast alpha and beta to all lanes
    vbroadcastsd %xmm0, %ymm8   // ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9   // ymm9 = beta

    // Initialize loop counter i = 0
    xorl    %r12d, %r12d        // r12 = i

    // We'll use r13 = row pointer offset, r14 = column index

.Lrow_loop:
    cmpq    %rbp, %r12          // i >= n ? done
    jge     .Ldone

    // Compute sum for row i:
    // We'll accumulate in ymm10 = alpha*sumA + beta*sumB
    // First compute sumA = dot(A[i], x) and sumB = dot(B[i], x)

    // Compute row offsets
    imulq   %rbp, %r12          // i*n
    movq    %r12, %r13          // r13 = i*n

    // Pointer to A row i: A + i*n
    leaq    (%rsi,%r13,8), %r14 // A + 8*(i*n)
    // Pointer to B row i: B + i*n
    leaq    (%rdx,%r13,8), %r15 // B + 8*(i*n)

    // rcx = tmp (will hold sumA eventually)
    // r8  = x

    // Initialize accumulators for row dot product
    vxorpd  %ymm10, %ymm10, %ymm10   // sumA accumulator (will multiply by alpha later)
    vxorpd  %ymm11, %ymm11, %ymm11   // sumB accumulator

    // Loop over columns j = 0 .. n-1
    xorl    %ebx, %ebx              // j = 0

.Lcol_loop:
    cmpq    %rbp, %rbx
    jge     .Lcol_done

    // Load x[j] (scalar) into xmm2
    movsd   (%r8,%rbx,8), %xmm2     // x[j]
    vbroadcastsd %xmm2, %ymm2       // broadcast to ymm2

    // Load A[i,j]
    movsd   (%r14,%rbx,8), %xmm3    // A[i,j]
    vbroadcastsd %xmm3, %ymm3

    // Load B[i,j]
    movsd   (%r15,%rbx,8), %xmm4    // B[i,j]
    vbroadcastsd %xmm4, %ymm4

    // A[i,j]*x[j] into ymm5
    vmulpd  %ymm3, %ymm2, %ymm5

    // B[i,j]*x[j] into ymm6
    vmulpd  %ymm4, %ymm2, %ymm6

    // Accumulate into ymm10 and ymm11
    vaddpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm6, %ymm11, %ymm11

    incq    %rbx
    jmp     .Lcol_loop

.Lcol_done:
    // Now ymm10 has sumA (but in 4 doubles), ymm11 has sumB
    // Reduce ymm10 to a scalar sumA
    vextractf128 $1, %ymm10, %xmm5
    vaddpd  %xmm10, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     // xmm5[0] = sumA

    // Reduce ymm11 to sumB
    vextractf128 $1, %ymm11, %xmm6
    vaddpd  %xmm11, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6     // xmm6[0] = sumB

    // Compute alpha*sumA + beta*sumB
    vmulsd  %xmm5, %xmm8, %xmm7     // alpha*sumA
    vmulsd  %xmm6, %xmm9, %xmm6     // beta*sumB
    vaddsd  %xmm7, %xmm6, %xmm7     // result

    // Store to y[i]
    movq    %r13, %rax              // i*n (still in r13)
    movq    %rax, %r15              // temporarily
    movq    %r12, %rbx              // get i back (we clobbered it)
    // r12 was i originally, but we changed it to i*n => restore i
    movq    %r13, %rax
    // we need actual i = r12 before multiplication
    // So better compute directly:
    // r13 holds i*n, we need i for y index.
    // Use r15 for i
    movq    %r12, %r15              // r12 was still i? Wait we clobbered r12 in imul!
    // Indeed, we did imulq %rbp, %r12 so r12 = i*n
    // So we lost i. Let's fix by using a different register for row loop counter.

    // Since we clobbered r12, we need to redesign loop: use r14 for i.
    // We'll redo this properly below.
    jmp     .Lfix

// Instead of patching, we rewrite the loop properly now:

.text
.globl gesummv
.type gesummv, @function

gesummv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp

    movq    %rdi, %rbp          // n
    vbroadcastsd %xmm0, %ymm8   // alpha
    vbroadcastsd %xmm1, %ymm9   // beta

    xorl    %r12d, %r12d        // i = 0

.Lrow_loop:
    cmpq    %rbp, %r12
    jge     .Ldone

    // row offset = i*n
    movq    %r12, %r13
    imulq   %rbp, %r13          // r13 = i*n

    // pointers to row i in A and B
    leaq    (%rsi,%r13,8), %r14 // A_row
    leaq    (%rdx,%r13,8), %r15 // B_row

    // accumulators
    vxorpd  %ymm10, %ymm10, %ymm10   // sumA
    vxorpd  %ymm11, %ymm11, %ymm11   // sumB

    // column loop
    xorl    %ebx, %ebx          // j = 0
.Lcol_loop:
    cmpq    %rbp, %rbx
    jge     .Lcol_done

    movsd   (%r8,%rbx,8), %xmm2     // x[j]
    vbroadcastsd %xmm2, %ymm2

    movsd   (%r14,%rbx,8), %xmm3    // A[i,j]
    vbroadcastsd %xmm3, %ymm3

    movsd   (%r15,%rbx,8), %xmm4    // B[i,j]
    vbroadcastsd %xmm4, %ymm4

    vmulpd  %ymm3, %ymm2, %ymm5     // A*x
    vmulpd  %ymm4, %ymm2, %ymm6     // B*x

    vaddpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm6, %ymm11, %ymm11

    incq    %rbx
    jmp     .Lcol_loop

.Lcol_done:
    // reduce sumA
    vextractf128 $1, %ymm10, %xmm5
    vaddpd  %xmm10, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     // xmm5[0] = sumA

    // reduce sumB
    vextractf128 $1, %ymm11, %xmm6
    vaddpd  %xmm11, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6     // xmm6[0] = sumB

    // combine
    vmulsd  %xmm5, %xmm8, %xmm7     // alpha*sumA
    vmulsd  %xmm6, %xmm9, %xmm6     // beta*sumB
    vaddsd  %xmm7, %xmm6, %xmm7     // y[i]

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
