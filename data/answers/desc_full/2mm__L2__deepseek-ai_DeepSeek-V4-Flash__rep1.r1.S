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
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movsd   %xmm0, -40(%rbp)    # alpha
    movsd   %xmm1, -48(%rbp)    # beta
    movq    %r8, -56(%rbp)      # tmp
    movq    %r9, -64(%rbp)      # A
    movq    16(%rbp), %rax      # B
    movq    %rax, -72(%rbp)
    movq    24(%rbp), %rax      # C
    movq    %rax, -80(%rbp)
    movq    32(%rbp), %rax      # D
    movq    %rax, -88(%rbp)

    # We'll allocate all needed values on stack to avoid modifying callee-saved registers
    # ------------  tmp = alpha * A * B  (ni x nj) ------------
    movq    -8(%rbp), %rax      # ni
    xorq    %r10, %r10          # i
.Li_loop:
    cmpq    %rax, %r10
    jge     .Ldone_tmp
    movq    -16(%rbp), %r11     # nj
    xorq    %r9, %r9            # j
.Lj_loop:
    cmpq    %r11, %r9
    jge     .Lnext_i
    # dot product
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -24(%rbp), %rax     # nk
    xorl    %r8d, %r8d          # k
.Lk_loop:
    cmpq    %rax, %r8
    jge     .Lstore_tmp
    # A[i*nk + k]
    movq    -8(%rbp), %rcx      # ni
    movq    -24(%rbp), %rdx     # nk
    movq    %r10, %rsi
    imulq   %rdx, %rsi
    addq    %r8, %rsi
    movq    -64(%rbp), %rdi     # A
    vmovsd  (%rdi,%rsi,8), %xmm0
    # B[k*nj + j]
    movq    -16(%rbp), %rdx     # nj
    movq    %r8, %rsi
    imulq   %rdx, %rsi
    addq    %r9, %rsi
    movq    -72(%rbp), %rdi     # B
    vmovsd  (%rdi,%rsi,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    incq    %r8
    jmp     .Lk_loop
.Lstore_tmp:
    movsd   -40(%rbp), %xmm0    # alpha
    vmulsd  %xmm0, %xmm2, %xmm2
    # tmp[i*nj + j]
    movq    -16(%rbp), %rdx     # nj
    movq    %r10, %rsi
    imulq   %rdx, %rsi
    addq    %r9, %rsi
    movq    -56(%rbp), %rdi     # tmp
    vmovsd  %xmm2, (%rdi,%rsi,8)
    incq    %r9
    jmp     .Lj_loop
.Lnext_i:
    incq    %r10
    jmp     .Li_loop
.Ldone_tmp:

    # ------------  D = tmp * C + beta * D  (ni x nl) ------------
    movq    -8(%rbp), %rax      # ni
    xorq    %r10, %r10          # i
.Li2_loop:
    cmpq    %rax, %r10
    jge     .Ldone
    movq    -32(%rbp), %r11     # nl
    xorq    %r9, %r9            # l
.Ll_loop:
    cmpq    %r11, %r9
    jge     .Lnext_i2
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -16(%rbp), %rax     # nj
    xorl    %r8d, %r8d          # j
.Lj2_loop:
    cmpq    %rax, %r8
    jge     .Lstore_d
    # tmp[i*nj + j]
    movq    -16(%rbp), %rdx
    movq    %r10, %rsi
    imulq   %rdx, %rsi
    addq    %r8, %rsi
    movq    -56(%rbp), %rdi     # tmp
    vmovsd  (%rdi,%rsi,8), %xmm0
    # C[j*nl + l]
    movq    -32(%rbp), %rdx     # nl
    movq    %r8, %rsi
    imulq   %rdx, %rsi
    addq    %r9, %rsi
    movq    -80(%rbp), %rdi     # C
    vmovsd  (%rdi,%rsi,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    incq    %r8
    jmp     .Lj2_loop
.Lstore_d:
    # D[i*nl + l] = tmp_val + beta * D[i*nl + l]
    movq    -32(%rbp), %rdx     # nl
    movq    %r10, %rsi
    imulq   %rdx, %rsi
    addq    %r9, %rsi
    movq    -88(%rbp), %rdi     # D
    vmovsd  (%rdi,%rsi,8), %xmm0
    movsd   -48(%rbp), %xmm1    # beta
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rsi,8)
    incq    %r9
    jmp     .Ll_loop
.Lnext_i2:
    incq    %r10
    jmp     .Li2_loop
.Ldone:

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
