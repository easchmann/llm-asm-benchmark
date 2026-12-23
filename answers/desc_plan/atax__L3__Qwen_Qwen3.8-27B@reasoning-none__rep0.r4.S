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
    xorps   %xmm0, %xmm0      # xmm0 = 0.0
    movq    %r12, %r11        # r11 = n
    movq    %r15, %rax        # rax = y
    shrq    $1, %r11          # r11 = n/2 (number of SSE2 vector loads of 2 doubles)
.Lzero_vec:
    testq   %r11, %r11
    jle     .Lzero_tail
    movupd  %xmm0, (%rax)
    addq    $16, %rax
    decq    %r11
    jmp     .Lzero_vec
.Lzero_tail:
    movq    %r12, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Lstep1_outer
.Lzero_tail_loop:
    movsd   %xmm0, (%rax)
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
    xorps   %xmm0, %xmm0      # acc = 0
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx        # rcx = n for tail calc
    shrq    $1, %r11          # r11 = n/2
    movq    %r14, %rdx        # rdx = x pointer
.Ls1_vec:
    testq   %r11, %r11
    jle     .Ls1_tail
    movupd  (%rax), %xmm1
    addq    $16, %rax
    movupd  (%rdx), %xmm2
    addq    $16, %rdx
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    decq    %r11
    jmp     .Ls1_vec
.Ls1_tail:
    movq    %rcx, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Ls1_store
.Ls1_tail_loop:
    movsd   (%rax), %xmm1
    addq    $8, %rax
    movsd   (%rdx), %xmm2
    addq    $8, %rdx
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    decq    %r11
    jnz     .Ls1_tail_loop
.Ls1_store:
    popq    %r11              # recover i
    movsd   %xmm0, (%r10, %r11, 8)
    incq    %r11
    jmp     .Lstep1_outer

    # ===== Step 2: y = A^T * u =====
    # y initialized to 0 already
.Lstep2_outer:
    cmpq    %rbx, %r11
    jge     .Latax_done
    # i = r11
    movsd   (%r10, %r11, 8), %xmm1
    # Broadcast scalar to both lanes of xmm1
    shufpd  $0, %xmm1, %xmm1  # broadcast element 0 to both lanes

    imulq   %r12, %r11, %rax
    leaq    (%r13, %rax, 8), %rax
    pushq   %r11              # save i
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx
    shrq    $1, %r11
    movq    %r15, %rdx        # rdx = y pointer
.Ls2_vec:
    testq   %r11, %r11
    jle     .Ls2_tail
    movupd  (%rax), %xmm2
    addq    $16, %rax
    mulpd   %xmm2, %xmm1      # xmm2 = A_row[0..1] * u[i]
    movupd  (%rdx), %xmm3
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%rdx)
    addq    $16, %rdx
    decq    %r11
    jmp     .Ls2_vec
.Ls2_tail:
    movq    %rcx, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Ls2_next
.Ls2_tail_loop:
    movsd   (%rax), %xmm2
    addq    $8, %rax
    mulsd   %xmm1, %xmm2
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %rdx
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
