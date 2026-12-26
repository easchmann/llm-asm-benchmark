    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments (System V):
    # %rdi = n
    # %rsi = L (base pointer)
    # %rdx = x (base pointer)
    # %rcx = y (base pointer)

    # Save arguments to caller-saved registers
    movq %rdi, %r8          # r8 = n
    movq %rsi, %r9          # r9 = current row pointer in L (starts at L)
    movq %rdx, %r10         # r10 = x base pointer
    movq %rcx, %r11         # r11 = y pointer

    # Check if n == 0 (though problem says n >= 1)
    testq %r8, %r8
    jle .Ldone

    # Calculate row stride for L: n * 8
    # We'll compute this once and keep it in a register
    movq %r8, %rax
    imulq $8, %rax           # rax = n * 8 (row stride in bytes)
    movq %rax, %r13          # r13 = row stride

    # Loop variable: i from 0 to n-1
    # We'll use r12 as the outer loop counter (i)
    xorl %r12d, %r12d       # i = 0

.Louter_loop:
    # r12 = i (current row index)
    # r9 = pointer to L[i, 0]
    # r10 = x base
    # r11 = pointer to y[i]

    # For row i, compute dot product: sum_{j=0}^{i} L[i,j] * x[j]
    # Number of elements to sum: m = i + 1
    # We need to process up to i+1 elements

    # Compute m = i + 1
    movq %r12, %rax
    addq $1, %rax            # rax = m = i + 1

    # Initialize accumulator to zero
    vxorps %ymm0, %ymm0, %ymm0

    # r14 = column offset j, starting at 0
    xorl %r14d, %r14d

    # Inner loop: process chunks of 4
    # We need to be careful: we can only use elements j=0 to j=i
    # So the maximum j we can access is i

.Linner_loop:
    # Check if we can process 4 more elements
    # We need at least 4 elements remaining: rax >= 4
    cmpq $4, %rax
    jl .Linner_tail

    # Load 4 doubles from L row i, starting at column j (r14)
    # Address: r9 + r14 * 8
    leaq (%r9, %r14, 8), %r15
    vmovapd (%r15), %ymm1

    # Load 4 doubles from x, starting at index j (r14)
    leaq (%r10, %r14, 8), %r15
    vmovapd (%r15), %ymm2

    # Fused multiply-add: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Advance: j += 4, m -= 4
    addq $4, %r14
    subq $4, %rax

    # Loop back if m >= 4
    cmpq $4, %rax
    jge .Linner_loop

.Linner_tail:
    # Handle remaining r = rax elements (0 <= r < 4)
    testq %rax, %rax
    je .Linner_done

    # Scalar tail processing: sum L[i, j+k] * x[j+k] for k = 0 to rax-1
    # r14 is the current column offset j
    # r9 points to L[i, 0]
    # r10 is x base

    xorl %r15d, %r15d       # k = 0
.Ltail_loop:
    # Index = r14 + r15
    leaq (%r14, %r15, 1), %r13
    # Load L[i, j+k]
    leaq (%r9, %r13, 8), %r13
    vmovsd (%r13), %xmm1
    # Load x[j+k]
    leaq (%r10, %r13, 8), %r13
    vmovsd (%r13), %xmm2
    # Multiply and add to lane 0 of accumulator
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $1, %r15
    cmpq %rax, %r15
    jl .Ltail_loop

.Linner_done:
    # Horizontal sum of the 4 lanes in ymm0
    # Extract high 128 bits into xmm1
    vextractf128 $1, %ymm0, %xmm1

    # Add low 128 bits (xmm0) and high 128 bits (xmm1)
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has [l0+l2, l1+l3, ?, ?]

    # Swap the two doubles in xmm0 and add
    # Use vshufpd to swap lanes: $0x11 means swap
    vshufpd $0x11, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result to y[i]
    vmovsd %xmm0, (%r11)

    # Advance to next row
    # r9 += row_stride
    # r11 += 8
    # i += 1
    addq %r13, %r9
    addq $8, %r11
    addq $1, %r12

    # Check if i < n
    cmpq %r8, %r12
    jl .Louter_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
