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

    # Save arguments that we need later
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # nl
    movq    %r8,  %r14      # nm

    # Load stack arguments
    movq    16(%rbp), %rax  # A
    movq    %rax, -8(%rbp)
    movq    24(%rbp), %rax  # B
    movq    %rax, -16(%rbp)
    movq    32(%rbp), %rax  # F
    movq    %rax, -24(%rbp)
    movq    40(%rbp), %rax  # C
    movq    %rax, -32(%rbp)
    movq    48(%rbp), %rax  # D
    movq    %rax, -40(%rbp)
    movq    56(%rbp), %rax  # G
    movq    %rax, -48(%rbp)

    # ------------------------------------------------------------
    # 1. Compute E = A * B   (ni x nj)
    #    E is at r9, row-major, dimensions ni x nj
    # ------------------------------------------------------------
    xorl    %eax, %eax
.L_loop_i:
    cmpq    %r10, %rax
    jge     .L_done_loop_i
    # for j = 0..nj-1
    xorl    %ecx, %ecx
.L_loop_j:
    cmpq    %r11, %rcx
    jge     .L_done_loop_j
    # zero sum
    xorpd   %xmm0, %xmm0
    # for k = 0..nk-1
    xorl    %edx, %edx
.L_loop_k:
    cmpq    %r12, %rdx
    jge     .L_done_loop_k
    # index: i*nk + k
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    shlq    $3, %rsi
    movq    -8(%rbp), %rdi       # A
    movsd   (%rdi,%rsi), %xmm1
    # index: k*nj + j
    movq    %rdx, %rsi
    imulq   %r11, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    movq    -16(%rbp), %rdi      # B
    mulsd   (%rdi,%rsi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .L_loop_k
.L_done_loop_k:
    # store E[i*nj + j] = sum
    movq    %rax, %rsi
    imulq   %r11, %rsi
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
    #    F is at -24(%rbp)
    # ------------------------------------------------------------
    movq    -24(%rbp), %rdx      # F pointer
    xorl    %eax, %eax
.L_loop_i2:
    cmpq    %r11, %rax
    jge     .L_done_loop_i2
    xorl    %ecx, %ecx
.L_loop_j2:
    cmpq    %r13, %rcx
    jge     .L_done_loop_j2
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi
.L_loop_k2:
    cmpq    %r14, %rsi
    jge     .L_done_loop_k2
    # index: i*nm + k
    movq    %rax, %rdi
    imulq   %r14, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    movq    -32(%rbp), %r8  # C
    movsd   (%r8,%rdi), %xmm1
    # index: k*nl + j
    movq    %rsi, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    movq    -40(%rbp), %r8  # D
    mulsd   (%r8,%rdi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    jmp     .L_loop_k2
.L_done_loop_k2:
    # store F[i*nl + j]
    movq    %rax, %rsi
    imulq   %r13, %rsi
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
    #    G is at -48(%rbp)
    # ------------------------------------------------------------
    movq    -48(%rbp), %rdx      # G pointer
    xorl    %eax, %eax
.L_loop_i3:
    cmpq    %r10, %rax
    jge     .L_done_loop_i3
    xorl    %ecx, %ecx
.L_loop_j3:
    cmpq    %r13, %rcx
    jge     .L_done_loop_j3
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi
.L_loop_k3:
    cmpq    %r11, %rsi
    jge     .L_done_loop_k3
    # E[i*nj + k]
    movq    %rax, %rdi
    imulq   %r11, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    movsd   (%r9,%rdi), %xmm1
    # F[k*nl + j]
    movq    %rsi, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    movq    -24(%rbp), %r8  # F pointer
    mulsd   (%r8,%rdi), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rsi
    jmp     .L_loop_k3
.L_done_loop_k3:
    # store G[i*nl + j]
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    movsd   %xmm0, (%rdx,%rsi)
    incq    %rcx
    jmp     .L_loop_j3
.L_done_loop_j3:
    incq    %rax
    jmp     .L_loop_i3
.L_done_loop_i3:

    # restore and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
