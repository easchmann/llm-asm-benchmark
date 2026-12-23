    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # tsteps
    movq    %rsi, %r12      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # B

    # r15 = n-1
    leaq    -1(%r12), %r15

    # r8  = n^2 * 8
    movq    %r12, %r8
    imulq   %r12, %r8
    shlq    $3, %r8

    # r9  = -n^2 * 8
    movq    %r8, %r9
    negq    %r9

    # r10 = n * 8
    leaq    (,%r12,8), %r10

    # r11 = -n * 8
    movq    %r10, %r11
    negq    %r11

    xorl    %esi, %esi       # t = 0
    jmp     .Lt_test

.Lt_loop:
    # ==================== Phase 1: B = f(A) ====================
    # i loop
    movq    $1, %rbp         # i = 1
    jmp     .L1_i_test
.L1_i_loop:
    # j loop
    movq    $1, %rdi         # j = 1
    jmp     .L1_j_test
.L1_j_loop:
    # compute offset = ((i*n + j)*n + 1) * 8
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rdi, %rax
    imulq   %r12, %rax
    addq    $1, %rax
    shlq    $3, %rax

    # rax now holds byte offset. Compute A_base (source) and B_base (dest)
    movq    %rax, %rcx       # save offset
    leaq    (%r13,%rcx), %rax # A_base = A + offset
    leaq    (%r14,%rcx), %rdx # B_base = B + offset

    # inner k loop counter = n-2
    leaq    -2(%r12), %rcx
    jmp     .L1_k_test
.L1_k_loop:
    # load center and all neighbours from A
    movsd   (%rax), %xmm0
    movsd   %xmm0, %xmm7         # keep a0

    # plus_i (A[i+1,j,k])
    movsd   (%rax,%r8), %xmm1
    addsd   %xmm1, %xmm0

    # minus_i (A[i-1,j,k])
    movsd   (%rax,%r9), %xmm2
    addsd   %xmm2, %xmm0

    # plus_j (A[i,j+1,k])
    movsd   (%rax,%r10), %xmm3
    addsd   %xmm3, %xmm0

    # minus_j (A[i,j-1,k])
    movsd   (%rax,%r11), %xmm4
    addsd   %xmm4, %xmm0

    # plus_k (A[i,j,k+1])
    movsd   8(%rax), %xmm5
    addsd   %xmm5, %xmm0

    # minus_k (A[i,j,k-1])
    movsd   -8(%rax), %xmm6
    addsd   %xmm6, %xmm0

    # add 2*a0
    addsd   %xmm7, %xmm0
    addsd   %xmm7, %xmm0

    # multiply by 0.125
    mulsd   .Lc125(%rip), %xmm0

    # store to B
    movsd   %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
.L1_k_test:
    testq   %rcx, %rcx
    jg      .L1_k_loop

    incq    %rdi
.L1_j_test:
    cmpq    %r15, %rdi
    jl      .L1_j_loop

    incq    %rbp
.L1_i_test:
    cmpq    %r15, %rbp
    jl      .L1_i_loop

    # ==================== Phase 2: A = f(B) ====================
    # i loop
    movq    $1, %rbp
    jmp     .L2_i_test
.L2_i_loop:
    # j loop
    movq    $1, %rdi
    jmp     .L2_j_test
.L2_j_loop:
    # compute offset = ((i*n + j)*n + 1) * 8
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rdi, %rax
    imulq   %r12, %rax
    addq    $1, %rax
    shlq    $3, %rax

    # B_base (source) = B + offset, A_base (dest) = A + offset
    movq    %rax, %rcx
    leaq    (%r14,%rcx), %rax   # B_base
    leaq    (%r13,%rcx), %rdx   # A_base

    # inner k loop counter = n-2
    leaq    -2(%r12), %rcx
    jmp     .L2_k_test
.L2_k_loop:
    movsd   (%rax), %xmm0
    movsd   %xmm0, %xmm7

    # plus_i (B[i+1,j,k])
    movsd   (%rax,%r8), %xmm1
    addsd   %xmm1, %xmm0

    # minus_i (B[i-1,j,k])
    movsd   (%rax,%r9), %xmm2
    addsd   %xmm2, %xmm0

    # plus_j (B[i,j+1,k])
    movsd   (%rax,%r10), %xmm3
    addsd   %xmm3, %xmm0

    # minus_j (B[i,j-1,k])
    movsd   (%rax,%r11), %xmm4
    addsd   %xmm4, %xmm0

    # plus_k (B[i,j,k+1])
    movsd   8(%rax), %xmm5
    addsd   %xmm5, %xmm0

    # minus_k (B[i,j,k-1])
    movsd   -8(%rax), %xmm6
    addsd   %xmm6, %xmm0

    addsd   %xmm7, %xmm0
    addsd   %xmm7, %xmm0

    mulsd   .Lc125(%rip), %xmm0
    movsd   %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
.L2_k_test:
    testq   %rcx, %rcx
    jg      .L2_k_loop

    incq    %rdi
.L2_j_test:
    cmpq    %r15, %rdi
    jl      .L2_j_loop

    incq    %rbp
.L2_i_test:
    cmpq    %r15, %rbp
    jl      .L2_i_loop

    incq    %rsi
.Lt_test:
    cmpq    %rbx, %rsi
    jl      .Lt_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lc125:
    .double 0.125

    .size heat3d, .-heat3d
