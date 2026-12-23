    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers where needed
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movsd   %xmm0, -8(%rbp)     # alpha (spill)
    movsd   %xmm1, -16(%rbp)    # beta  (spill)
    movq    %r8, %rbx           # tmp
    movq    %r9, %rcx           # A
    # B is at 16(%rbp)
    # C is at 24(%rbp)
    # D is at 32(%rbp)

    movq    16(%rbp), %rdx      # B
    movq    24(%rbp), %r8       # C
    movq    32(%rbp), %r9       # D

    # ------------  tmp = alpha * A * B  (ni x nj) ------------
    # loop i = 0 .. ni-1
    xorq    %r10, %r10          # i
.Li_loop:
    cmpq    %r12, %r10
    jge     .Ldone_tmp
    # loop j = 0 .. nj-1
    xorq    %r11, %r11          # j
.Lj_loop:
    cmpq    %r13, %r11
    jge     .Lnext_i
    # compute dot product of row i of A and column j of B
    # tmp[i*nj + j] = sum_{k=0}^{nk-1} A[i*nk + k] * B[k*nj + j]
    vxorpd  %xmm2, %xmm2, %xmm2   # accumulator
    xorl    %eax, %eax            # k
.Lk_loop:
    cmpq    %r14, %rax
    jge     .Lstore_tmp
    # load A[i*nk + k]
    movq    %r10, %rsi
    imulq   %r14, %rsi
    addq    %rax, %rsi
    leaq    (%rcx,%rsi,8), %rsi
    vmovsd  (%rsi), %xmm0
    # load B[k*nj + j]
    movq    %rax, %rdi
    imulq   %r13, %rdi
    addq    %r11, %rdi
    leaq    (%rdx,%rdi,8), %rdi
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    incq    %rax
    jmp     .Lk_loop
.Lstore_tmp:
    # scale by alpha
    movsd   -8(%rbp), %xmm0
    vmulsd  %xmm0, %xmm2, %xmm2
    # store to tmp[i*nj + j]
    movq    %r10, %rsi
    imulq   %r13, %rsi
    addq    %r11, %rsi
    leaq    (%rbx,%rsi,8), %rsi
    vmovsd  %xmm2, (%rsi)
    incq    %r11
    jmp     .Lj_loop
.Lnext_i:
    incq    %r10
    jmp     .Li_loop
.Ldone_tmp:

    # ------------  D = tmp * C + beta * D  (ni x nl) ------------
    # loop i = 0 .. ni-1
    xorq    %r10, %r10          # i
.Li2_loop:
    cmpq    %r12, %r10
    jge     .Ldone
    # loop l = 0 .. nl-1
    xorq    %r11, %r11          # l
.Ll_loop:
    cmpq    %r15, %r11
    jge     .Lnext_i2
    # compute tmp row i times C column l : sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l]
    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %eax, %eax          # j
.Lj2_loop:
    cmpq    %r13, %rax
    jge     .Lstore_d
    # load tmp[i*nj + j]
    movq    %r10, %rsi
    imulq   %r13, %rsi
    addq    %rax, %rsi
    leaq    (%rbx,%rsi,8), %rsi
    vmovsd  (%rsi), %xmm0
    # load C[j*nl + l]
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %r11, %rdi
    leaq    (%r8,%rdi,8), %rdi
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    incq    %rax
    jmp     .Lj2_loop
.Lstore_d:
    # D[i*nl + l] = tmp_val * 1 + beta * D[i*nl + l]
    movq    %r10, %rsi
    imulq   %r15, %rsi
    addq    %r11, %rsi
    leaq    (%r9,%rsi,8), %rsi
    vmovsd  (%rsi), %xmm0       # old D
    movsd   -16(%rbp), %xmm1    # beta
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    incq    %r11
    jmp     .Ll_loop
.Lnext_i2:
    incq    %r10
    jmp     .Li2_loop
.Ldone:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
