    .text
    .globl gemver
    .type gemver, @function

// gemver(long n, double alpha, double beta, double *A,
//        const double *u1, const double *v1, const double *u2, const double *v2,
//        double *w, double *x, const double *y, const double *z)
// rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
// stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r14              // n
    movq    %rsi, %r15              // A
    movq    %rdx, %rbx              // u1
    movq    %rcx, %r12              // v1
    movq    %r8,  %r13              // u2
    movq    %r9,  %r11              // v2

    movq    16(%rbp), %r10          // w
    movq    24(%rbp), %r9           // x
    movq    32(%rbp), %r8           // y
    movq    40(%rbp), %rcx          // z

    vbroadcastsd %xmm0, %ymm14      // alpha
    vbroadcastsd %xmm1, %ymm15      // beta

    // === Part 1: A += u1*v1^T + u2*v2^T ===
    xorl    %ebp, %ebp               // i = 0
.Lrow_A:
    cmpq    %r14, %rbp
    jge     .Ldone_A

    vbroadcastsd (%rbx,%rbp,8), %ymm8   // u1[i]
    vbroadcastsd (%r13,%rbp,8), %ymm9   // u2[i]

    imulq   %r14, %rbp, %rax
    leaq    (%r15,%rax,8), %rsi        // A_row

    xorl    %edi, %edi                 // j = 0
.Lcol_A:
    cmpq    %r14, %rdi
    jge     .Lnext_A_row

    vmovupd (%r12,%rdi,8), %ymm10      // v1[j..j+3]
    vmovupd (%r11,%rdi,8), %ymm11      // v2[j..j+3]

    vmulpd  %ymm8, %ymm10, %ymm0       // u1[i]*v1[j]
    vmulpd  %ymm9, %ymm11, %ymm1       // u2[i]*v2[j]
    vaddpd  %ymm1, %ymm0, %ymm2        // sum

    vmovupd (%rsi,%rdi,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rdi,8)

    addq    $4, %rdi
    jmp     .Lcol_A

.Lnext_A_row:
    incq    %rbp
    jmp     .Lrow_A
.Ldone_A:

    // === Part 2: x = beta * A^T * y + x + z ===
    // First compute temp = A^T * y
    // We'll compute into a temporary stack area (n doubles)
    // Since n is runtime, allocate space on stack: need 8*n bytes
    movq    %r14, %rax
    shlq    $3, %rax                 // n*8
    subq    %rax, %rsp               // allocate space for temp
    movq    %rsp, %rsi               // temp pointer

    // Loop i (rows of result) – i = 0..n-1
    xorl    %ebp, %ebp               // i = 0
.Lrow_T:
    cmpq    %r14, %rbp
    jge     .Ldone_T

    vxorpd  %ymm0, %ymm0, %ymm0      // sum = 0
    xorl    %edi, %edi               // j = 0
.Lcol_T:
    cmpq    %r14, %rdi
    jge     .Lstore_T

    // temp[i] += A[j*n+i] * y[j]
    imulq   %r14, %rdi, %rax
    addq    %rbp, %rax               // index = j*n + i
    vmovsd  (%r15,%rax,8), %xmm1     // A[j*n+i]
    vmovsd  (%r8,%rdi,8), %xmm2      // y[j]
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rdi
    jmp     .Lcol_T
.Lstore_T:
    vmovsd  %xmm0, (%rsi,%rbp,8)     // temp[i]
    incq    %rbp
    jmp     .Lrow_T
.Ldone_T:

    // Now x = beta * temp + x + z
    xorl    %ebp, %ebp
.Lrow_x:
    cmpq    %r14, %rbp
    jge     .Ldone_x

    vmovsd  (%rsi,%rbp,8), %xmm0     // temp[i]
    vmulpd  %xmm15, %xmm0, %xmm0     // beta*temp[i]
    vmovsd  (%r9,%rbp,8), %xmm1      // x[i]
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  (%rcx,%rbp,8), %xmm1     // z[i]
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r9,%rbp,8)      // store back to x

    incq    %rbp
    jmp     .Lrow_x
.Ldone_x:

    // === Part 3: w += alpha * A * x ===
    // Note: x was updated, so it's now the updated x.
    // Loop over rows i of A
    xorl    %ebp, %ebp               // i = 0
.Lrow_w:
    cmpq    %r14, %rbp
    jge     .Ldone_w

    vxorpd  %ymm0, %ymm0, %ymm0      // sum = 0
    xorl    %edi, %edi               // j = 0
.Lcol_w:
    cmpq    %r14, %rdi
    jge     .Lstore_w

    imulq   %r14, %rbp, %rax
    addq    %rdi, %rax               // index = i*n + j
    vmovsd  (%r15,%rax,8), %xmm1     // A[i*n+j]
    vmovsd  (%r9,%rdi,8), %xmm2      // x[j] (updated)
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rdi
    jmp     .Lcol_w
.Lstore_w:
    vmulpd  %xmm14, %xmm0, %xmm0     // alpha * sum
    vmovsd  (%r10,%rbp,8), %xmm1     // w[i]
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r10,%rbp,8)     // store back to w

    incq    %rbp
    jmp     .Lrow_w
.Ldone_w:

    // Restore stack and return
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
