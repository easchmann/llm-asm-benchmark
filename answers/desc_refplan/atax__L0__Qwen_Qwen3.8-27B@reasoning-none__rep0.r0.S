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

    # Use caller-saved registers only:
    # rdi = m (loop counter for rows)
    # rsi = n
    # rdx = pointer to current row of A
    # rcx = x (base pointer)
    # r8  = y (base pointer)
    # r9  = pointer into tmp (current row element)
    # r10 = column index j
    # r11 = n & -4 (n rounded down to multiple of 4)

    # Compute r11 = n & -4 (n rounded down to multiple of 4)
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y: set all n elements to 0.0
    # Vector part: process 4 doubles at a time
    xorl    %r10d, %r10d
    xorps   %xmm0, %xmm0
    vzeroupper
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

    xorps   %xmm0, %xmm0  # zero out for reuse if needed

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
    # Load A[i][j..j+3] and x[j..j+3]
    vmulpd  (%rcx, %r10, 8), (%rdx, %r10, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     5b
6:
    # Scalar part: remaining elements
    cmpq    %rsi, %r10
    jge     7f
    vmulpd  (%rcx, %r10, 8), (%rdx, %r10, 8), %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     6b
7:
    # Reduce ymm0: sum the 4 lanes
    # Move upper 128 bits to lower, add
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    # Now xmm0 has lane0+lane2 in lower, lane1+lane3 in upper
    # Use shufpd to add
    vshufpd $0x1, %xmm0, %xmm0, %xmm1  # swap lanes: [1,0,3,2]
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now lower two lanes each have partial sums
    # Add the two remaining values
    vaddsd  8(%rsp), %xmm0, %xmm0      # WRONG - let me reconsider
    # Actually, after shufpd with 0x1: 
    # original [a,b,c,d] -> [b,a,d,c]
    # add: [a+b, b+a, c+d, d+c]
    # We just need element 0 and element 1 of the result... wait
    # Let me redo: after vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 = [a+c, b+d, a+c, b+d]  (since shufpd 0x1 on [a,b,c,d] gives [b,a,d,c])
    # Hmm, let me think again.
    # Initial: xmm0 = [a, b, c, d]
    # vextractf128 $1: xmm1 = [c, d, -, -]  (upper 128)
    # vaddpd xmm1, xmm0: xmm0 = [a+c, b+d, c+e, d+f] but only lower 128 matters = [a+c, b+d]
    # Now vshufpd $1, xmm0, xmm0: 
    #   imm 0x1 means: [1, 0, 3, 2] pattern
    #   xmm0 was [a+c, b+d, a+c, b+d] (full 128-bit, but we only care about lower 64-bit pairs)
    #   Actually xmm0 is 128-bit: [a+c, b+d, a+c, b+d]
    #   shufpd 0x1: new[0]=old[1]=b+d, new[1]=old[0]=a+c, new[2]=old[3]=b+d, new[3]=old[2]=a+c
    #   So xmm1 = [b+d, a+c, b+d, a+c]
    # vaddpd xmm1, xmm0: xmm0 = [a+b+c+d, a+b+c+d, ...]
    # So xmm0[0] is the full sum. Good.
    vshufpd $0x1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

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
    vmulpd  (%rdx, %r10, 8), %ymm1, %ymm2
    vaddpd  %ymm2, (%r8, %r10, 8), %ymm2
    vmovapd %ymm2, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     8b
9:
    # Scalar part
    cmpq    %rsi, %r10
    jge     11f
    vmulpd  (%rdx, %r10, 8), %xmm1, %xmm2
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
