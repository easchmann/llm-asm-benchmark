// void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
//
// x1 = x1 + A * y_1
// x2 = x2 + A^T * y_2
//
// Args (SysV AMD64):
//   rdi = n
//   rsi = x1
//   rdx = x2
//   rcx = y_1
//   r8  = y_2
//   r9  = A
//
// Row-major A: A[i*n+j]

    .text
    .globl mvt
    .type mvt,@function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    // Save args into stable registers
    movq    %rdi, %rbp      // n
    movq    %rsi, %r12      // x1
    movq    %rdx, %r13      // x2
    movq    %rcx, %r14      // y_1
    movq    %r8,  %r15      // y_2
    movq    %r9,  %rbx      // A

    // ---- Part 1: x1 = x1 + A * y_1 ----
    // For each row i: x1[i] += sum_j A[i*n+j] * y_1[j]
    xorq    %r10, %r10      // i = 0

.Lrow_loop:
    cmpq    %rbp, %r10
    jge     .Lpart2_init

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   // r9 = &A[i*n]  (row base)

    xorq    %r11, %r11           // j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  // acc vector (4 doubles)
    vxorpd  %xmm1, %xmm1, %xmm1  // scalar acc

    movq    %rbp, %rcx
    subq    $4, %rcx
    // process 4 at a time while j+4 <= n
.Lrow_vec:
    cmpq    %rcx, %r11
    jg      .Lrow_tail_setup

    vmovupd (%r9,%r11,8), %ymm2
    vmovupd (%r14,%r11,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %r11
    jmp     .Lrow_vec

.Lrow_tail_setup:
    // horizontal sum of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1, %xmm1

.Lrow_tail:
    cmpq    %rbp, %r11
    jge     .Lrow_store

    vmovsd  (%r9,%r11,8), %xmm2
    vmovsd  (%r14,%r11,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r11
    jmp     .Lrow_tail

.Lrow_store:
    vmovsd  (%r12,%r10,8), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lpart2_init:
    // ---- Part 2: x2 = x2 + A^T * y_2 ----
    // x2[j] += sum_i A[i*n+j] * y_2[i]
    // Iterate i (rows), for each row broadcast y_2[i] and accumulate into x2 vector
    // We need an accumulator array for x2; accumulate directly into x2 memory per row.
    xorq    %r10, %r10      // i = 0

.Lcol_row_loop:
    cmpq    %rbp, %r10
    jge     .Ldone_body

    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%rbx,%rax,8), %r9   // r9 = &A[i*n] row base

    vmovsd  (%r15,%r10,8), %xmm5     // y_2[i] scalar
    vmovddup %xmm5, %xmm5            // duplicate low into both lanes of xmm
    vinsertf128 $1, %xmm5, %ymm5, %ymm5  // broadcast to ymm5 (all 4 lanes = y_2[i])

    xorq    %r11, %r11
    movq    %rbp, %rcx
    subq    $4, %rcx

.Lcol_vec:
    cmpq    %rcx, %r11
    jg      .Lcol_tail

    vmovupd (%r9,%r11,8), %ymm2        // A[i, j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2        // * y_2[i]
    vmovupd (%r13,%r11,8), %ymm3       // x2[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r11,8)

    addq    $4, %r11
    jmp     .Lcol_vec

.Lcol_tail:
    cmpq    %rbp, %r11
    jge     .Lcol_next_row

    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%r13,%r11,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r11,8)

    incq    %r11
    jmp     .Lcol_tail

.Lcol_next_row:
    incq    %r10
    jmp     .Lcol_row_loop

.Ldone_body:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size mvt, .-mvt
