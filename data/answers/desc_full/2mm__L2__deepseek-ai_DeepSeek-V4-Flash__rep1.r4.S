    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp

    # After pushes, stack layout:
    # rbp   -> saved rbp
    # rbp+8 -> saved r15
    # rbp+16-> saved r14
    # rbp+24-> saved r13
    # rbp+32-> saved r12
    # rbp+40-> saved rbx
    # rbp+48-> return address
    # rbp+56-> tmp
    # rbp+64-> A
    # rbp+72-> B
    # rbp+80-> C
    # rbp+88-> D

    # Save arguments in stack for easy access
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movq    %r8, -40(%rbp)      # tmp
    movq    %r9, -48(%rbp)      # A
    movq    72(%rbp), %rax
    movq    %rax, -56(%rbp)     # B
    movq    80(%rbp), %rax
    movq    %rax, -64(%rbp)     # C
    movq    88(%rbp), %rax
    movq    %rax, -72(%rbp)     # D
    movsd   %xmm0, -80(%rbp)    # alpha
    movsd   %xmm1, -88(%rbp)    # beta

    # Phase 1: tmp = alpha * A * B
    movq    -8(%rbp), %rax      # ni
    testq   %rax, %rax
    jle     .Ldone_tmp
    xorl    %ecx, %ecx          # i = 0
.Li_loop:
    cmpq    %rax, %rcx
    jge     .Ldone_tmp
    movq    -16(%rbp), %rdx     # nj
    testq   %rdx, %rdx
    jle     .Lnext_i
    xorl    %r8d, %r8d          # j = 0
.Lj_loop:
    cmpq    %rdx, %r8
    jge     .Lnext_i
    vxorpd  %xmm2, %xmm2, %xmm2 # sum = 0
    movq    -24(%rbp), %r9      # nk
    testq   %r9, %r9
    jle     .Lstore_tmp
    xorl    %r10d, %r10d        # k = 0
.Lk_loop:
    cmpq    %r9, %r10
    jge     .Lstore_tmp
    # A[i*nk + k]
    movq    -24(%rbp), %r11
    imulq   %rcx, %r11
    addq    %r10, %r11
    movq    -48(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm0
    # B[k*nj + j]
    movq    -16(%rbp), %r11
    imulq   %r10, %r11
    addq    %r8, %r11
    movq    -56(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lk_loop
.Lstore_tmp:
    movsd   -80(%rbp), %xmm0
    vmulsd  %xmm0, %xmm2, %xmm2
    # tmp[i*nj + j] = sum
    movq    -16(%rbp), %r11
    imulq   %rcx, %r11
    addq    %r8, %r11
    movq    -40(%rbp), %rsi
    vmovsd  %xmm2, (%rsi,%r11,8)
    incq    %r8
    jmp     .Lj_loop
.Lnext_i:
    incq    %rcx
    jmp     .Li_loop
.Ldone_tmp:

    # Phase 2: D = tmp*C + beta*D
    movq    -8(%rbp), %rax      # ni
    testq   %rax, %rax
    jle     .Ldone
    xorl    %ecx, %ecx          # i = 0
.Li2_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movq    -32(%rbp), %rdx     # nl
    testq   %rdx, %rdx
    jle     .Lnext_i2
    xorl    %r8d, %r8d          # l = 0
.Ll_loop:
    cmpq    %rdx, %r8
    jge     .Lnext_i2
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -16(%rbp), %r9      # nj
    testq   %r9, %r9
    jle     .Lstore_d
    xorl    %r10d, %r10d        # j = 0
.Lj2_loop:
    cmpq    %r9, %r10
    jge     .Lstore_d
    # tmp[i*nj + j]
    movq    -16(%rbp), %r11
    imulq   %rcx, %r11
    addq    %r10, %r11
    movq    -40(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm0
    # C[j*nl + l]
    movq    -32(%rbp), %r11
    imulq   %r10, %r11
    addq    %r8, %r11
    movq    -64(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lj2_loop
.Lstore_d:
    # D[i*nl + l] = sum + beta*old_D
    movq    -32(%rbp), %r11
    imulq   %rcx, %r11
    addq    %r8, %r11
    movq    -72(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm0
    movsd   -88(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)
    incq    %r8
    jmp     .Ll_loop
.Lnext_i2:
    incq    %rcx
    jmp     .Li2_loop
.Ldone:

    addq    $80, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mm2, .-mm2
