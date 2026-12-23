.text
.globl atax
.type atax, @function
atax:
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Compute r11 = n & -4 (n rounded down to multiple of 4)
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y: set all n elements to 0.0
    # Vector part: process 4 doubles at a time
    xorl    %r10d, %r10d
    vxorpd  %ymm0, %ymm0, %ymm0
1:
    cmpq    %r11, %r10
    jge     2f
    vmovapd %ymm0, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     1b
2:
    # Scalar part: remaining elements
    cmpq    %rsi, %r10
    jge     3f
    vmovsd  %xmm0, (%r8, %r10, 8)
    addq    $1, %r10
    jmp     2b
3:

    # Main loop over rows i = 0 to m-1
    # rdi = remaining row count
    # rdx = pointer to current row of A (starts at A)
    # r9  = pointer to tmp[i] (starts at tmp)

4:
    cmpq    $0, %rdi
    jle     100f          # done with all rows

    # ---- Dot product: tmp[i] = sum_{j=0}^{n-1} A[i][j] * x[j] ----
    # Use ymm0 to accumulate in 4 lanes

    # Initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector part: j from 0 to r11 in steps of 4
    xorl    %r10d, %r10d
5:
    cmpq    %r11, %r10
    jge     6f
    # Load A[i][j..j+3] and x[j..j+3], multiply, add
    vmovapd (%rdx, %r10, 8), %ymm1
    vmovapd (%rcx, %r10, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    jmp     5b
6:
    # Scalar part: remaining elements
    cmpq    %rsi, %r10
    jge     7f
    vmovsd  (%rdx, %r10, 8), %xmm1
    vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     6b
7:
    # Reduce ymm0: sum the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    # Now xmm0 has [a+c, b+d, c+e, d+f] in 128-bit (lower two are what we need)
    # Use shufpd to combine
    vshufpd $0x1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0[0] now has the full sum

    # Store result to tmp[i]
    vmovsd  %xmm0, (%r9)

    # ---- Update y[j] += A[i][j] * tmp[i] for all j ----
    # Broadcast tmp[i] to ymm1
    vbroadcastsd (%r9), %ymm1

    # Vector part
    xorl    %r10d, %r10d
8:
    cmpq    %r11, %r10
    jge     9f
    # y[j..j+3] += A[i][j..j+3] * s
    vmovapd (%rdx, %r10, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, (%r8, %r10, 8), %ymm2
    vmovapd %ymm2, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     8b
9:
    # Scalar part
    cmpq    %rsi, %r10
    jge     11f
    vmovsd  (%rdx, %r10, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, (%r8, %r10, 8), %xmm2
    vmovsd  %xmm2, (%r8, %r10, 8)
    addq    $1, %r10
    jmp     9b
11:
    # Advance to next row
    leaq    0(%rdx, %rsi, 8), %rdx   # rdx += 8*n
    addq    $8, %r9                   # r9 += 8 (next tmp element)
    decq    %rdi                      # rdi--
    jmp     4b

100:
    vzeroupper
    ret
.size atax, .-atax
