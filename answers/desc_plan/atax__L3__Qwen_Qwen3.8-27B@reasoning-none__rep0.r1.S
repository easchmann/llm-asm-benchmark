# AT&T syntax, x86-64 Linux, System V calling convention
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

    .text
    .globl atax
    .p2align 4

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi,   %rbx      # rbx = m
    movq    %rsi,   %r12      # r12 = n
    movq    %rdx,   %r13      # r13 = A
    movq    %rcx,   %r14      # r14 = x
    movq    %r8,    %r15      # r15 = y
    movq    %r9,    %r10      # r10 = tmp

    testq   %rbx, %rbx
    jz      .Latax_done
    testq   %r12, %r12
    jz      .Latax_done

    # ===== Zero out y (n elements) =====
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %r11        # r11 = n
    movq    %r15, %rax        # rax = y
    shrq    $2, %r11
.Lzero_vec:
    testq   %r11, %r11
    jle     .Lzero_tail
    vmovapd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r11
    jmp     .Lzero_vec
.Lzero_tail:
    movq    %r12, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Lstep1_outer
.Lzero_tail_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Lzero_tail_loop

    # ===== Step 1: u = A*x, stored in tmp (size m) =====
    xorq    %r11, %r11        # r11 = i
.Lstep1_outer:
    cmpq    %rbx, %r11
    jge     .Lstep2_outer
    # i = r11, compute A row start
    imulq   %r12, %r11, %rax  # rax = i * n
    leaq    (%r13, %rax, 8), %rax  # rax = &A[i*n]
    # Dot product of A row i with x
    pushq   %r11              # save i
    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx        # rcx = n for tail calc
    shrq    $2, %r11          # r11 = n/4
.Ls1_vec:
    testq   %r11, %r11
    jle     .Ls1_tail
    vmovapd (%rax), %ymm1
    addq    $32, %rax
    vmovapd (%r14), %ymm2
    addq    $32, %r14
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    decq    %r11
    jmp     .Ls1_vec
.Ls1_tail:
    movq    %rcx, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Ls1_store
.Ls1_tail_loop:
    vmovsd  (%rax), %xmm1
    addq    $8, %rax
    vmovsd  (%r14), %xmm2
    addq    $8, %r14
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    decq    %r11
    jnz     .Ls1_tail_loop
.Ls1_store:
    popq    %r11              # recover i
    vmovsd  %xmm0, (%r10, %r11, 8)
    incq    %r11
    jmp     .Lstep1_outer

    # ===== Step 2: y = A^T * u =====
    # y initialized to 0 already
.Lstep2_outer:
    cmpq    %rbx, %r11
    jge     .Latax_done
    # i = r11
    vmovsd  (%r10, %r11, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    imulq   %r12, %r11, %rax
    leaq    (%r13, %rax, 8), %rax
    pushq   %r11              # save i
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx
    shrq    $2, %r11
.Ls2_vec:
    testq   %r11, %r11
    jle     .Ls2_tail
    vmovapd (%rax), %ymm2
    addq    $32, %rax
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovapd (%r15), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovapd %ymm3, (%r15)
    addq    $32, %r15
    decq    %r11
    jmp     .Ls2_vec
.Ls2_tail:
    movq    %rcx, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Ls2_next
.Ls2_tail_loop:
    vmovsd  (%rax), %xmm2
    addq    $8, %rax
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r15), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15)
    addq    $8, %r15
    decq    %r11
    jnz     .Ls2_tail_loop
.Ls2_next:
    popq    %r11
    incq    %r11
    jmp     .Lstep2_outer

.Latax_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
