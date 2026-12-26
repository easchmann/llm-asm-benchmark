    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # We will use:
    # rsi: pointer to current row of L (advances by 8*n per row)
    # rdx: pointer to x (base, we index into it)
    # rcx: pointer to y (base, we index into it)
    # rdi: n
    # r8: row index i
    # r9: column index j
    # r10: i+1 (number of valid entries in row i)
    # r11: r10 & ~3 (largest multiple of 4 <= i+1)
    # r12: 8*n bytes (row stride in L)
    # ymm0: accumulator for dot product
    # ymm1: temporary

    testq %rdi, %rdi
    je .Lend

    # Compute row stride: 8 * n
    # r12 = n * 8
    movq %rdi, %r12
    salq $3, %r12           # r12 = 8*n

    # Initialize
    xorq %r8, %r8          # i = 0

.Lrow_loop:
    # r8 = i
    # rsi points to L[i][0]
    # rdx points to x[0]
    # rcx points to y[0]

    # Clear accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Determine r11 = largest multiple of 4 <= i+1
    leaq 1(%r8), %r10      # r10 = i + 1
    andq $-4, %r10         # r10 = r10 & ~3

    # Vector part: process 4 doubles at a time from column 0 to r10-1
    # rsi points to L[i][0]
    # x base is in rdx
    # r9 = current column offset, starts at 0

    movq %r10, %r11        # r11 = limit (multiple of 4)
    xorq %r9, %r9

.Lvec_loop:
    cmpq %r9, %r11
    jge .Lvec_done
    # Load L[i][j..j+3] from rsi + 8*r9
    # Load x[j..j+3] from rdx + 8*r9
    vmovupd 0(%rsi, %r9, 8), %ymm1
    vmulpd 0(%rdx, %r9, 8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r9
    jmp .Lvec_loop
.Lvec_done:

    # Scalar part: process remaining elements from column r9 to i (inclusive)
    # r9 is now at r10, which is the next unprocessed column
    # We need to go from r9 to r8 (i), inclusive
.Lscalar_loop:
    cmpq %r9, %r8
    jg .Lscalar_done
    # Load L[i][r9] from rsi + 8*r9
    # Load x[r9] from rdx + 8*r9
    vmovsd 0(%rsi, %r9, 8), %xmm1
    vmulsd 0(%rdx, %r9, 8), %xmm1, %xmm1
    # Add to ymm0 (lane 0)
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %r9
    jmp .Lscalar_loop
.Lscalar_done:

    # Store result: y[i] = ymm0 (lane 0)
    # y + 8*i
    vmovsd %xmm0, 0(%rcx, %r8, 8)

    # Advance to next row
    # rsi += 8 * n
    addq %r12, %rsi

    # Increment row index
    incq %r8
    cmpq %r8, %rdi
    jl .Lrow_loop

.Lend:
    vzeroupper
    ret

    .size trmv, .-trmv
