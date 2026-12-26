    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp

    # After pushing 6 regs, the stack layout is:
    # [rbp] saved rbp
    # [rbp+8] saved r15
    # [rbp+16] saved r14
    # [rbp+24] saved r13
    # [rbp+32] saved r12
    # [rbp+40] saved rbx
    # [rbp+48] return address
    # [rbp+56] tmp
    # [rbp+64] A
    # [rbp+72] B
    # [rbp+80] C
    # [rbp+88] D

    # Save all arguments to stack for easy access
    # Integer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack args: B at 72(%rbp), C at 80(%rbp), D at 88(%rbp)
    # Float args: xmm0=alpha, xmm1=beta

    # We'll allocate some local space
    subq    $80, %rsp

    # Save arguments in local stack slots
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8, -40(%rbp)     # tmp pointer
    movq    %r9, -48(%rbp)     # A pointer
    movq    72(%rbp), %rax
    movq    %rax, -56(%rbp)    # B pointer
    movq    80(%rbp), %rax
    movq    %rax, -64(%rbp)    # C pointer
    movq    88(%rbp), %rax
    movq    %rax, -72(%rbp)    # D pointer
    movsd   %xmm0, -80(%rbp)   # alpha
    movsd   %xmm1, -88(%rbp)   # beta

    # Phase 1: Compute tmp = alpha * A * B  (tmp is ni x nj)
    movq    -8(%rbp), %rax     # ni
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
    # Compute dot product sum = 0
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -24(%rbp), %r9      # nk
    testq   %r9, %r9
    jle     .Lstore_tmp
    xorl    %r10d, %r10d        # k = 0
.Lk_loop:
    cmpq    %r9, %r10
    jge     .Lstore_tmp
    # Load A[i*nk + k]
    movq    -24(%rbp), %r11     # nk
    imulq   %rcx, %r11          # i*nk
    addq    %r10, %r11          # i*nk + k
    movq    -48(%rbp), %rsi     # A base
    vmovsd  (%rsi,%r11,8), %xmm0
    # Load B[k*nj + j]
    movq    -16(%rbp), %r11     # nj
    imulq   %r10, %r11          # k*nj
    addq    %r8, %r11           # k*nj + j
    movq    -56(%rbp), %rsi     # B base
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lk_loop
.Lstore_tmp:
    # Multiply by alpha
    movsd   -80(%rbp), %xmm0
    vmulsd  %xmm0, %xmm2, %xmm2
    # Store to tmp[i*nj + j]
    movq    -16(%rbp), %r11     # nj
    imulq   %rcx, %r11          # i*nj
    addq    %r8, %r11           # i*nj + j
    movq    -40(%rbp), %rsi     # tmp base
    vmovsd  %xmm2, (%rsi,%r11,8)
    incq    %r8
    jmp     .Lj_loop
.Lnext_i:
    incq    %rcx
    jmp     .Li_loop
.Ldone_tmp:

    # Phase 2: Compute D = tmp*C + beta*D  (D is ni x nl)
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
    # Compute sum = 0
    vxorpd  %xmm2, %xmm2, %xmm2
    movq    -16(%rbp), %r9      # nj
    testq   %r9, %r9
    jle     .Lstore_d
    xorl    %r10d, %r10d        # j = 0
.Lj2_loop:
    cmpq    %r9, %r10
    jge     .Lstore_d
    # Load tmp[i*nj + j]
    movq    -16(%rbp), %r11
    imulq   %rcx, %r11          # i*nj
    addq    %r10, %r11          # i*nj + j
    movq    -40(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm0
    # Load C[j*nl + l]
    movq    -32(%rbp), %r11
    imulq   %r10, %r11          # j*nl
    addq    %r8, %r11           # j*nl + l
    movq    -64(%rbp), %rsi
    vmovsd  (%rsi,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    jmp     .Lj2_loop
.Lstore_d:
    # D[i*nl + l] = sum + beta*old_D
    movq    -32(%rbp), %r11
    imulq   %rcx, %r11          # i*nl
    addq    %r8, %r11           # i*nl + l
    # Load old D value
    movq    -72(%rbp), %rsi     # D base
    vmovsd  (%rsi,%r11,8), %xmm0
    # Load beta
    movsd   -88(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    # Add sum
    vaddsd  %xmm2, %xmm0, %xmm0
    # Store result
    vmovsd  %xmm0, (%rsi,%r11,8)
    incq    %r8
    jmp     .Ll_loop
.Lnext_i2:
    incq    %rcx
    jmp     .Li2_loop
.Ldone:

    # Epilogue
    addq    $80, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mm2, .-mm2
