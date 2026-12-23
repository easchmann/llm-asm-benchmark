# trmv: y = L * x where L is lower-triangular n x n matrix (row-major)
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 ABI: rdi=n, rsi=L, rdx=x, rcx=y
# Uses AVX2 (ymm registers, 4 doubles per vector). n >= 1, no aliasing.

.section .text
.balign 32
.globl trmv
.type trmv,@function

trmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # rbp = n
    movq    %rsi, %r12        # r12 = L (base)
    movq    %rdx, %r13        # r13 = x (base)
    movq    %rcx, %r14        # r14 = y (base)

    testq   %rbp, %rbp
    jle     .L_done           # n <= 0 (should not happen per spec)

    # Main loop over rows i = 0 .. n-1
    xorl    %r15d, %r15d      # r15 = i (row index)
.L_outer:
    # Compute pointer to start of row i: L + i*n
    movq    %r15, %rax
    imulq   %rbp, %rax        # rax = i * n
    leaq    (%r12,%rax,8), %rsi   # rsi = &L[i*n] (row i start)
    leaq    (%r14,%r15,8), %rdi   # rdi = &y[i]

    # Vectorized dot product for j = 0 .. i (inclusive)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = accumulator (4 doubles)
    xorl    %eax, %eax            # j = 0

    # Number of elements to process: i+1
    leaq    1(%r15), %rbx         # rbx = i+1
    cmpq    $4, %rbx
    jl      .L_scalar_loop

    # Vector loop: process 4 elements per iteration
    # Run while (j + 4) <= (i+1)  =>  j <= i-3
.L_vec_loop:
    vmovupd (%rsi,%rax,8), %ymm1      # load 4 L[i][j..j+3]
    vmovupd (%r13,%rax,8), %ymm2      # load 4 x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = L * x
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rax
    # Continue while rax + 4 <= rbx  =>  rax <= rbx - 4
    leaq    -4(%rbx), %rdx
    cmpq    %rdx, %rax
    jle     .L_vec_loop

    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add pairs
    vhaddpd %xmm0, %xmm0, %xmm0       # sum all 4

    # Remainder scalar loop for remaining j values
.L_scalar_loop:
    cmpq    %rbx, %rax
    jge     .L_store
.L_scalar:
    vmovsd  (%rsi,%rax,8), %xmm1      # L[i][j]
    vmovsd  (%r13,%rax,8), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1       # product
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .L_scalar

.L_store:
    vmovsd  %xmm0, (%rdi)             # y[i] = dot

    # Next row
    addq    $1, %r15
    cmpq    %rbp, %r15
    jl      .L_outer

.L_done:
    # Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv
