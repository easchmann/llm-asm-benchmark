.section .text
.global trmv
.type trmv, @function
trmv:
    # System V AMD64 ABI arguments:
    #   rdi = n (long)
    #   rsi = L (const double*)
    #   rdx = x (const double*)
    #   rcx = y (double*)

    testq   %rdi, %rdi          # if n <= 0 return (n>=1 per spec, but safe)
    jle     .Lreturn

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          # rbp = n
    movq    %rsi, %r12          # r12 = L base
    movq    %rdx, %r13          # r13 = x base
    movq    %rcx, %r14          # r14 = y base

    xorl    %ebx, %ebx          # rbx = row index i = 0

.Lrow_loop:
    # Compute row base address: &L[i, 0] = L + i * n * 8
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n
    leaq    (%r12,%rax,8), %r15 # r15 = &L[i, 0]

    # Accumulator in xmm0
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax          # rax = column index j = 0
    movq    %rbx, %r8           # r8 = i (last column index for this row)

    # Vectorized loop: process 2 elements per iteration while j+1 <= i
    cmpq    $1, %r8
    jl      .Lscalar_only       # i == 0, only one element (j=0)

    # Number of 2-element chunks = (i + 1) / 2
    leaq    1(%r8), %r9         # r9 = i + 1
    shrq    %r9                 # r9 = (i + 1) >> 1
    testq   %r9, %r9
    jz      .Lscalar_tail

.Lvec_loop:
    movupd  (%r15,%rax,8), %xmm1   # load L[i, j], L[i, j+1]
    movupd  (%r13,%rax,8), %xmm2   # load x[j], x[j+1]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %rax
    decq    %r9
    jnz     .Lvec_loop

    # Horizontal add of the two partial sums in xmm0 (SSE2)
    movapd  %xmm0, %xmm1
    movhlps %xmm0, %xmm1      # xmm1[63:0] = xmm0[127:64]
    addsd   %xmm1, %xmm0      # xmm0[63:0] += xmm1[63:0]

    # If (i + 1) is odd, one element remains (j == i)
    testb   $1, %r8b          # (i + 1) odd <=> i even
    jz      .Lstore_result

.Lscalar_tail:
    movsd   (%r15,%rax,8), %xmm1
    mulsd   (%r13,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    jmp     .Lstore_result

.Lscalar_only:
    # i == 0: single element L[0,0] * x[0]
    movsd   (%r15), %xmm0
    mulsd   (%r13), %xmm0

.Lstore_result:
    movsd   %xmm0, (%r14,%rbx,8)   # y[i] = sum

    incq    %rbx
    cmpq    %rbp, %rbx
    jne     .Lrow_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lreturn:
    ret

.size trmv, .-trmv
