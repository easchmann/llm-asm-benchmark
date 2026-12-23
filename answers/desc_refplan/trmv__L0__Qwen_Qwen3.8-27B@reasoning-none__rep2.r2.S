# trmv(long n, const double *L, const double *x, double *y)
# System V: n=rdi, L=rsi, x=rdx, y=rcx
# Uses AVX 256-bit operations

    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Registers:
    #   rdi = n (row count), also used for stride
    #   rsi = L base pointer, advanced per row
    #   rdx = x pointer (constant)
    #   rcx = y pointer, advanced per row
    #   r8  = i (row index)
    #   r9  = j (column index, for scalar tail)
    #   r10 = i+1
    #   r11 = (i+1) & -4  (number of vector elements)
    #   r12 = temporary for vector loop

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8

.Lrow_loop:
    # r8 = i
    # rsi = pointer to L[i][0]
    # rdx = pointer to x[0]
    # rcx = pointer to y[i]

    # Compute i+1
    leaq    1(,%r8), %r10      # r10 = i + 1

    # Number of vector elements: (i+1) & -4
    movq    %r10, %r11
    andq    $-4, %r11          # r11 = (i+1) rounded down to multiple of 4

    # Zero accumulator ymm0
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # Vector loop: process r11/4 groups of 4
    testq   %r11, %r11
    jz      .Lscalar_start

    xorq    %r12, %r12         # r12 = j offset in elements

.Lvec_loop:
    # Load L[i][r12..r12+3] from rsi + r12*8
    # Load x[r12..r12+3] from rdx + r12*8
    vmovapd (%rsi, %r12, 8), %ymm1
    vmulpd  (%rdx, %r12, 8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r12
    subq    $4, %r11
    jg      .Lvec_loop

.Lscalar_start:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [a+c, b+d]
    vpermilpd   $1, %xmm0, %xmm1    # xmm1 = [b+d, a+c]
    vaddpd      %xmm1, %xmm0, %xmm0 # xmm0 = [a+b+c+d, a+b+c+d]

    # Scalar tail: process j from r12 to i (inclusive)
    # r12 = number of elements processed in vector part
    # We need j = r12, r12+1, ..., r8 (i.e., while j <= i)

    movq    %r12, %r9          # r9 = j (starting column for scalar)
    cmpq    %r8, %r9
    jg      .Lstore_result     # if r9 > i, no scalar tail

.Lscalar_loop:
    vmovsd  (%rsi, %r9, 8), %xmm1
    vmulsd  (%rdx, %r9, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lscalar_loop

.Lstore_result:
    vmovsd  %xmm0, (%rcx)      # y[i] = sum

    # Advance to next row
    addq    $8, %rcx                   # y += 8
    leaq    (,%rdi, 8), %r12           # r12 = n*8
    addq    %r12, %rsi                 # L row pointer += n*8
    incq    %r8                        # i++
    cmpq    %rdi, %r8
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
