.text
.globl gesummv
.type gesummv, @function

// void gesummv(long n, double alpha, double beta,
//              const double *A, const double *B, double *tmp,
//              const double *x, double *y)
// n in rdi, alpha in xmm0, beta in xmm1,
// A in rsi, B in rdx, tmp in rcx, x in r8, y in r9

gesummv:
    // save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // save pointers in callee-saved registers
    movq    %rsi, %r12              // r12 = A
    movq    %rdx, %r13              // r13 = B
    movq    %rcx, %r14              // r14 = tmp (unused)
    movq    %r8,  %r15              // r15 = x
    movq    %r9,  %rbx              // rbx = y

    // broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm10      // ymm10 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm11      // ymm11 = beta  (4 copies)

    testq   %rdi, %rdi
    jle     .Ldone                  // if n <= 0, return (never happens, but safe)

    xorl    %ecx, %ecx              // i = 0

.Louter:
    // compute row offset = i * n * 8
    movq    %rdi, %rax              // rax = n
    imulq   %rcx, %rax              // rax = i * n
    shlq    $3, %rax                // rax = byte offset for this row

    // row pointers for A and B
    leaq    (%r12,%rax), %rsi       // rsi = &A[i][0]
    leaq    (%r13,%rax), %rdx       // rdx = &B[i][0]

    // zero vector accumulator (4 doubles)
    vxorpd  %ymm12, %ymm12, %ymm12
    // zero scalar accumulator for remainder
    vxorpd  %xmm13, %xmm13, %xmm13

    xorl    %r8d, %r8d              // j = 0

    // number of vector iterations = n / 4
    movq    %rdi, %r9
    shrq    $2, %r9

    testq   %r9, %r9
    jz      .Lscalar_loop           // if n < 4, skip vector loop

.Lvec_loop:
    // load A[i][j..j+3] and B[i][j..j+3]
    vmovupd (%rsi,%r8,8), %ymm0     // ymm0 = A[i][j..j+3]
    vmovupd (%rdx,%r8,8), %ymm1     // ymm1 = B[i][j..j+3]

    // t = alpha*A + beta*B
    vmulpd  %ymm10, %ymm0, %ymm0    // ymm0 = alpha * A
    vmulpd  %ymm11, %ymm1, %ymm1    // ymm1 = beta * B
    vaddpd  %ymm1, %ymm0, %ymm0     // ymm0 = t

    // load x[j..j+3]
    movq    %r15, %rax
    vmovupd (%rax,%r8,8), %ymm1     // ymm1 = x[j..j+3]

    // accumulate t * x
    vmulpd  %ymm1, %ymm0, %ymm0     // ymm0 = t * x
    vaddpd  %ymm0, %ymm12, %ymm12   // acc += t * x

    addq    $4, %r8                 // j += 4
    decq    %r9
    jnz     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %r8               // j < n?
    jge     .Lrow_done

    // load A[i][j] and B[i][j] as scalars
    movsd   (%rsi,%r8,8), %xmm0     // xmm0 = A[i][j]
    movsd   (%rdx,%r8,8), %xmm1     // xmm1 = B[i][j]

    mulsd   %xmm10, %xmm0           // xmm0 = alpha * A
    mulsd   %xmm11, %xmm1           // xmm1 = beta * B
    addsd   %xmm1, %xmm0            // xmm0 = alpha*A + beta*B

    // load x[j]
    movq    %r15, %rax
    movsd   (%rax,%r8,8), %xmm1     // xmm1 = x[j]
    mulsd   %xmm1, %xmm0            // xmm0 = t * x[j]
    addsd   %xmm0, %xmm13           // scalar_acc += t * x[j]

    incq    %r8
    jmp     .Lscalar_loop

.Lrow_done:
    // horizontal sum of vector accumulator ymm12 (4 doubles)
    vextractf128 $1, %ymm12, %xmm14 // xmm14 = lanes 2,3
    vaddpd  %xmm12, %xmm14, %xmm14  // xmm14 = (0+2), (1+3)
    vhaddpd %xmm14, %xmm14, %xmm14  // xmm14[0] = sum of all 4 lanes

    // add scalar remainder
    vaddsd  %xmm13, %xmm14, %xmm14  // final result in low 64 bits of xmm14

    // store to y[i]
    movsd   %xmm14, (%rbx,%rcx,8)

    incq    %rcx                    // i++
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    // restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
