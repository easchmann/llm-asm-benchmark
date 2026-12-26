# trmv(long n, const double *L, const double *x, double *y)
# System V: n=rdi, L=rsi, x=rdx, y=rcx
# Uses AVX 256-bit operations

    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Preserve callee-saved registers we use (rbx, r12-r15)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Registers:
    #   rdi = n (row count)
    #   rsi = L base pointer
    #   rdx = x pointer (constant)
    #   rcx = y pointer
    #   r8  = i (row index)
    #   r9  = j (column index)
    #   r10 = i+1
    #   r11 = (i+1) & -4
    #   r12 = temporary (callee-saved, we save/restore)
    #   r13 = temporary
    #   r14 = temporary
    #   r15 = temporary

    # Save n, L, x, y in callee-saved regs for safekeeping
    movq    %rdi, %r12         # r12 = n
    movq    %rsi, %r13         # r13 = L base
    movq    %rdx, %r14         # r14 = x base
    movq    %rcx, %r15         # r15 = y base

    # Check if n <= 0
    testq   %r12, %r12
    jle     .Lrestore

    # Set up pointers
    movq    %r13, %rsi         # rsi = L row pointer
    movq    %r15, %rcx         # rcx = y row pointer

.Lrow_loop:
    # Current row pointer in rsi, y element pointer in rcx
    # Compute i from rcx offset: i = (rcx - r15) / 8
    subq    %r15, %rcx         # temporary: offset in bytes
    shrq    $3, %rcx           # rcx = i
    movq    %rcx, %r8          # r8 = i

    # Compute i+1
    leaq    1(,%r8), %r10      # r10 = i + 1

    # Number of vector elements: (i+1) & -4
    movq    %r10, %r11
    andq    $-4, %r11          # r11 = (i+1) rounded down to multiple of 4

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Restore y pointer to current position
    # Actually let's just keep rcx as i and use separate pointer
    # Let me restructure: use r9 as y pointer for current row

    # Let me use a cleaner approach:
    # rsi = &L[i*n] (advance by n*8 each iteration)
    # r9 = &y[i] (advance by 8 each iteration)

    # Recompute pointers properly
    # We already have rsi pointing to current row start
    # We need y pointer for current row
    leaq    (,%r8, 8), %r9
    addq    %r15, %r9          # r9 = &y[i]

    # Vector loop: process r11/4 groups of 4
    testq   %r11, %r11
    jz      .Lscalar_start

    xorl    %eax, %eax         # eax = 0 (element offset)

.Lvec_loop:
    # Load L[i][r12..r12+3] from rsi + r12*8
    # Load x[r12..r12+3] from r14 + r12*8
    vmovapd (%rsi, %rax, 8), %ymm1
    vmulpd  (%r14, %rax, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    subq    $4, %r11
    jg      .Lvec_loop

.Lscalar_start:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [a+c, b+d]
    vpermilpd   $1, %xmm0, %xmm1    # xmm1 = [b+d, a+c]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [a+b+c+d, a+b+c+d]

    # Scalar tail: process j from rax to i (inclusive)
    movq    %rax, %r11          # r11 = starting column for scalar
    cmpq    %r8, %r11
    jg      .Lstore_result      # if r11 > i, no scalar tail

.Lscalar_loop:
    vmovsd  (%rsi, %r11, 8), %xmm1
    vmulsd  (%r14, %r11, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %r8, %r11
    jle     .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm0, (%r9)        # y[i] = sum

    # Advance to next row
    incq    %r8                        # i++
    cmpq    %r12, %r8
    jge     .Lend_loop

    # Advance L row pointer by n*8
    leaq    (,%r12, 8), %rax
    addq    %rax, %rsi                 # rsi += n*8

    jmp     .Lrow_loop

.Lend_loop:
.Lrestore:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
