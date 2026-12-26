    .text
    .globl bicg
    .type bicg, @function

// void bicg(long m, long n, const double *A, double *s,
//           double *q, const double *p, const double *r)
// rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rbp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    16(%rbp), %r10          // r pointer
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    /* ---- zero s[0..m-1] ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r11
    andq    $-4, %r11               // m & ~3
    je      .Lzero_tail
.Lzero_loop4:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzero_loop4
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lzero_end
.Lzero_loop1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero_loop1
.Lzero_end:

    /* ---- main row loop ---- */
    movq    %rdx, %r12              // A row pointer
    xorq    %r13, %r13              // i = 0
    movq    %rdi, %r14
    andq    $-4, %r14               // m4 = m & ~3  (vector trip count)

.Lrow_loop:
    /* broadcast r[i] */
    vbroadcastsd (%r10,%r13,8), %ymm3

    vxorpd  %ymm1, %ymm1, %ymm1     // vector accumulator for q[i]
    xorq    %rax, %rax              // j = 0

    testq   %r14, %r14
    je      .Lcol_reduce

.Lcol_loop4:
    vmovupd (%r12,%rax,8), %ymm0        // A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm2         // p[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm1     // acc += A*p
    vmovupd (%rcx,%rax,8), %ymm4        // s[j..j+3]
    vfmadd231pd %ymm3, %ymm0, %ymm4     // s += r[i]*A
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lcol_loop4

.Lcol_reduce:
    /* horizontal sum of ymm1 -> xmm1 (scalar), done BEFORE the scalar
       tail because vfmadd231sd would clobber the upper lanes. */
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1         // xmm1[63:0] = partial q[i]

    cmpq    %rdi, %rax
    jae     .Lcol_store
.Lcol_loop1:
    vmovsd  (%r12,%rax,8), %xmm0
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1         // scalar accumulate, no lane clobber
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm0, %xmm0         // r[i]*A[i][j]  (low lane of ymm3)
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcol_loop1

.Lcol_store:
    vmovsd  %xmm1, (%r8,%r13,8)

    leaq    (%r12,%rdi,8), %r12     // next row
    incq    %r13
    cmpq    %rsi, %r13
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
