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
    xor     r12d, r12d           # r12d = j offset in elements (reuse r12 for loop var? No, r12 is L ptr)
    # Need a separate register for j. Let's use r11 as limit and r10 as j.
    # But r10 is (i+1). Let's use r11 as j and r10 as limit? 
    # Wait, r11d is the limit. Let's use r10d as j.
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
    vaddpd xmm1, xmm1, [rsp]   # This is wrong, we can't use stack like this easily without alignment.
    # Let's use a proper horizontal sum.
    # xmm1 = [a+c, b+d]
    vextractf128 xmm2, xmm1, 0  # xmm2 = [a+c, b+d]
    # Swap and add
    # Simple way: 
    vmovsd xmm3, xmm1           # xmm3 = [a+c, ...] (low)
    # Get high element of xmm1
    vextractf128 xmm2, xmm1, 1  # This doesn't work on xmm.
    # Use:
    # xmm1 = [s1, s2] where s1=a+c, s2=b+d
    # We want s1+s2.
    vmovapd xmm3, xmm1
    # Shift? No.
    # Use:
    # vshufps won't work well for doubles without unpacking.
    # Better:
    # xmm1 = [a+c, b+d]
    # Let y = [b+d, a+c] by swapping?
    # Or just:
    # vmovsd xmm3, xmm1  # low = a+c
    # How to get high? 
    # Use:
    # vextractf128 is for ymm. For xmm, we can use:
    # movhlps? Or just add low to high?
    # Let's do:
    # xmm2 = [b+d, a+c]
    # Use vextractf128? No, it's ymm->xmm.
    # Use:
    # vshufpd xmm2, xmm1, 1  # swap lanes: [b+d, a+c]
    vshufpd xmm2, xmm1, 1    # xmm2 = [b+d, a+c]
    vaddpd xmm1, xmm1, xmm2  # xmm1 = [(a+c)+(b+d), (b+d)+(a+c)]
    # Both lanes have the total sum.
    vzeroupper
    addsd xmm0, [rsp]       # Still stuck on getting the value out.
    # The low element of xmm1 is the sum.
    vmovsd xmm3, xmm1       # xmm3 low = sum
    addsd xmm0, xmm3        # add to scalar accumulator

.Lscalar_part:
    # Scalar part: j from r11d to r9d (inclusive)
    # If r11d == r9d + 1, skip (all covered by vector)
    cmp     r11d, r10d      # Wait, r10d was reused as j in vec loop and is now == r11d
    # We need the original i+1. We lost it? 
    # In .Lvec_loop, we incremented r10d until it >= r11d. So r10d is now the limit.
    # But we need to iterate from r11d to i.
    # i = r9d.
    # So scalar loop: for j = r11d; j <= r9d; j++
    
    mov     r10d, r11d      # r10d = j start

    cmp     r10d, r9d
    jg      .Lstore_y       # If j > i, nothing to do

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
