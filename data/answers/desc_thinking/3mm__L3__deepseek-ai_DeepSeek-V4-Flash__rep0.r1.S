    .text
    .globl mm3

# void mm3(
#   long ni,    // rdi
#   long nj,    // rsi
#   long nk,    // rdx
#   long nl,    // rcx
#   long nm,    // r8
#   double *E,  // r9
#   const double *A,   // stack +8
#   const double *B,   // stack +16
#   double *F,         // stack +24
#   const double *C,   // stack +32
#   const double *D,   // stack +40
#   double *G          // stack +48
# )

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers (must restore later)
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %rbx      # nm
    # E is in r9, will save to memory
    movq    %r9, -8(%rbp)   # save E

    # Load stack arguments into callee-saved registers
    movq    16(%rbp), %rax  # A
    movq    %rax, %r10
    movq    24(%rbp), %rax  # B
    movq    %rax, %r11
    movq    32(%rbp), %rax  # F
    movq    %rax, -16(%rbp)
    movq    40(%rbp), %rax  # C
    movq    %rax, -24(%rbp)
    movq    48(%rbp), %rax  # D
    movq    %rax, -32(%rbp)
    movq    56(%rbp), %rax  # G
    movq    %rax, -40(%rbp)

    # ------------------------------------------------------------
    # 1. Compute E = A * B   (ni x nj)
    #    E pointer is at -8(%rbp)
    #    A = r10, B = r11, ni = r12, nj = r13, nk = r14
    # ------------------------------------------------------------
    movq    -8(%rbp), %r9   # E
    xorl    %eax, %eax
.L_loop_i:
    cmpq    %r12, %rax
    jge     .L_done_loop_i
    # for j = 0..nj-1
    xorl    %ecx, %ecx
.L_loop_j:
    cmpq    %r13, %rcx
    jge     .L_done_loop_j
    # zero sum
    xorpd   %xmm0, %xmm0
    # for k = 0..nk-1
    xorl    %edx, %edx
.L_loop_k:
    cmpq    %r14, %rdx
    jge     .L_done_loop_k
    # index: i*nk + k
    movq    %rax, %rsi
    imulq   %r14, %rsi
    addq    %rdx, %rsi
    shlq    $3, %rsi
    movsd   (%r10,%rsi), %xmm1
    # index: k*nj + j
    movq    %rdx, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    mulsd   (%r11,%rsi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .L_loop_k
.L_done_loop_k:
    # store E[i*nj + j] = sum
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    movsd   %xmm0, (%r9,%rsi)
    incq    %rcx
    jmp     .L_loop_j
.L_done_loop_j:
    incq    %rax
    jmp     .L_loop_i
.L_done_loop_i:

    # ------------------------------------------------------------
    # 2. Compute F = C * D   (nj x nl)
    #    F pointer is at -16(%rbp)
    #    C = -24(%rbp), D = -32(%rbp), nj = r13, nl = r15, nm = rbx
    # ------------------------------------------------------------
    movq    -16(%rbp), %rdx      # F pointer
    movq    -24(%rbp), %r8       # C
    movq    -32(%rbp), %r9       # D
    xorl    %eax, %eax
.L_loop_i2:
    cmpq    %r13, %rax
    jge     .L_done_loop_i2
    xorl    %ecx, %ecx
.L_loop_j2:
    cmpq    %r15, %rcx
    jge     .L_done_loop_j2
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi
.L_loop_k2:
    cmpq    %rbx, %rsi
    jge     .L_done_loop_k2
    # index: i*nm + k
    movq    %rax, %rdi
    imulq   %rbx, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    movsd   (%r8,%rdi), %xmm1
    # index: k*nl + j
    movq    %rsi, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    mulsd   (%r9,%rdi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    jmp     .L_loop_k2
.L_done_loop_k2:
    # store F[i*nl + j]
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    movsd   %xmm0, (%rdx,%rsi)
    incq    %rcx
    jmp     .L_loop_j2
.L_done_loop_j2:
    incq    %rax
    jmp     .L_loop_i2
.L_done_loop_i2:

    # ------------------------------------------------------------
    # 3. Compute G = E * F   (ni x nl)
    #    G is at -40(%rbp), E at -8(%rbp), F at -16(%rbp)
    #    ni = r12, nl = r15, nj = r13
    # ------------------------------------------------------------
    movq    -40(%rbp), %rdx      # G pointer
    movq    -8(%rbp), %r9        # E pointer
    movq    -16(%rbp), %r8       # F pointer
    xorl    %eax, %eax
.L_loop_i3:
    cmpq    %r12, %rax
    jge     .L_done_loop_i3
    xorl    %ecx, %ecx
.L_loop_j3:
    cmpq    %r15, %rcx
    jge     .L_done_loop_j3
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi
.L_loop_k3:
    cmpq    %r13, %rsi
    jge     .L_done_loop_k3
    # E[i*nj + k]
    movq    %rax, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    movsd   (%r9,%rdi), %xmm1
    # F[k*nl + j]
    movq    %rsi, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    mulsd   (%r8,%rdi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    jmp     .L_loop_k3
.L_done_loop_k3:
    # store G[i*nl + j]
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    movsd   %xmm0, (%rdx,%rsi)
    incq    %rcx
    jmp     .L_loop_j3
.L_done_loop_j3:
    incq    %rax
    jmp     .L_loop_i3
.L_done_loop_i3:

    # restore callee-saved registers (they were pushed in order)
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
