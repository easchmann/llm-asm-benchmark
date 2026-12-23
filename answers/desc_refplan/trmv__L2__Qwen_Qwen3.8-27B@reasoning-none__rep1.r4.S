.text
.globl trmv
.type trmv, @function

trmv:
    # System V ABI:
    # rdi = n
    # rsi = L (n x n lower triangular, row-major)
    # rdx = x (length n)
    # rcx = y (length n, output)
    #
    # y[i] = sum_{j=0}^{i} L[i][j] * x[j]

    mov     r12, rsi              # r12 = L base pointer
    mov     r13, rdx              # r13 = x pointer
    mov     r14, rcx              # r14 = y pointer
    mov     r15, rdi              # r15 = n

    # Row stride in bytes
    lea     r8, [rdi*8]           # r8 = 8*n (bytes per row)

    xor     r9d, r9d              # r9 = i (row index), start at 0

.Lrow_loop:
    # r9d = i
    # Number of valid entries in this row: i + 1
    lea     r10d, [r9d + 1]       # r10d = i + 1

    # Vector part: process j from 0 to min(i+1, (i+1) & ~3)
    # r11d = (i+1) & ~3
    mov     r11d, r10d
    and     r11d, -4              # r11d = (i+1) rounded down to multiple of 4

    # Initialize scalar accumulator to 0
    vpxor   xmm0, xmm0, xmm0

    # If r11d > 0, do vector part
    test    r11d, r11d
    jle     .Lscalar_part

    # Vector loop: j = 0, 4, 8, ... while j < r11d
    # L[i][j] is at r12 + j*8
    # x[j] is at r13 + j*8

    # Use ymm0 as vector accumulator for the dot product
    vpxor   ymm0, ymm0, ymm0
    xor     r10d, r10d           # r10d = j = 0

.Lvec_loop:
    vmovapd ymm1, [r12 + r10d*8]       # L[i][j..j+3]
    vmulpd  ymm1, ymm1, [r13 + r10d*8] # * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1          # accumulate

    add     r10d, $4
    cmp     r10d, r11d
    jl      .Lvec_loop

    # Reduce ymm0 to scalar and add to xmm0
    # ymm0 = [a, b, c, d]
    vmovapd xmm1, ymm0          # xmm1 = lower: a, b
    vextractf128 xmm2, ymm0, 1  # xmm2 = upper: c, d
    vaddpd xmm1, xmm1, xmm2     # xmm1 = a+c, b+d

    # Now xmm1 = [a+c, b+d]
    # We want to sum these two doubles
    vshufpd xmm2, xmm1, 1       # xmm2 = [b+d, a+c] (swapped)
    vaddpd xmm1, xmm1, xmm2     # xmm1 = [(a+c)+(b+d), (b+d)+(a+c)]
    # Both lanes have the total sum. We only need one.
    vmovsd xmm3, xmm1           # xmm3 low = sum

    # Add to scalar accumulator
    vzeroupper                   # Clear YMM state after last YMM operation
    addsd xmm0, xmm3             # Add vector sum to scalar accumulator

.Lscalar_part:
    # Scalar part: j from r11d to r9d (inclusive)
    # r11d is the start of scalar part (first index not covered by vector)
    # r9d is the last valid index i

    mov     r10d, r11d          # r10d = j start

    cmp     r10d, r9d
    jg      .Lstore_y           # If j > i, nothing to do

.Lscalar_loop:
    movsd   xmm2, [r12 + r10d*8]   # L[i][j]
    mulsd   xmm2, [r13 + r10d*8]   # * x[j]
    addsd   xmm0, xmm2              # accumulate
    inc     r10d
    cmp     r10d, r9d
    jle     .Lscalar_loop

.Lstore_y:
    movsd   [r14 + r9d*8], xmm0     # y[i] = sum

    # Advance to next row
    add     r12, r8                  # L += 8*n
    inc     r9d
    cmp     r9d, r15
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
