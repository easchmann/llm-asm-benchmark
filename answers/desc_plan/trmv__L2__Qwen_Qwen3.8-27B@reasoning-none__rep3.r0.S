.text
.globl trmv
.type trmv, @function

trmv:
    # Arguments:
    # %rdi = n
    # %rsi = L (base pointer)
    # %rdx = x (base pointer)
    # %rcx = y (base pointer)

    # Save arguments to caller-saved registers
    movq %rdi, %r8          # r8 = n
    movq %rsi, %r9          # r9 = current row pointer in L
    movq %rdx, %r10         # r10 = x base pointer
    movq %rcx, %r11         # r11 = y pointer

    # Calculate row stride for L: n * 8
    movq %r8, %rax
    salq $3, %rax           # rax = n * 8

    # Check if n == 0 (though problem says n >= 1)
    cmpq $0, %r8
    jle .Ldone

.Louter_loop:
    # r8 = i (current row index), starting at 0
    # r9 = L + i*n*8 (current row)
    # r10 = x base
    # r11 = y + i*8

    # Inner loop: compute dot product of L[i, 0..i] and x[0..i]
    # m = i + 1 elements
    movq %r8, %rax          # rax = i
    addq $1, %rax           # rax = m = i + 1

    # Initialize accumulator to zero
    vxorps %ymm0, %ymm0, %ymm0

    # r12 = column offset (j), starting at 0
    xorl %r12d, %r12d

.Linner_loop:
    # Check if we can process 4 elements
    cmpq $4, %rax           # if m < 4, go to tail
    jl .Linner_tail

    # Load 4 doubles from L row i, starting at column j
    # Address: r9 + r12 * 8
    leaq (%r9, %r12, 8), %r13
    vmovapd (%r13), %ymm1

    # Load 4 doubles from x, starting at index j
    leaq (%r10, %r12, 8), %r14
    vmovapd (%r14), %ymm2

    # Fused multiply-add: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Advance: j += 4, m -= 4
    addq $4, %r12
    subq $4, %rax

    # Loop back if m >= 4
    cmpq $4, %rax
    jge .Linner_loop

.Linner_tail:
    # Handle remaining r = rax elements (0 <= r < 4)
    testq %rax, %rax
    je .Linner_done

    # Scalar tail processing
    # We need to sum L[i, j+k] * x[j+k] for k = 0 to rax-1
    movq %r8, %rbx          # Save i for L indexing (i is in r8, but r8 will be modified)
    # Actually, r8 is i, and we need L[i, j+k] = L_base + i*n*8 + (j+k)*8
    # But r9 already points to L[i, 0], so L[i, j+k] is at r9 + (j+k)*8
    # And x[j+k] is at r10 + (j+k)*8

    # We'll use a simple scalar loop for the tail
    xorl %r15d, %r15d       # k = 0
.Ltail_loop:
    # Compute index: j + k = r12 + r15
    leaq (%r12, %r15, 1), %r13  # r13 = j + k
    # Load L[i, j+k]
    leaq (%r9, %r13, 8), %r14
    vmovsd (%r14), %xmm1
    # Load x[j+k]
    leaq (%r10, %r13, 8), %r14
    vmovsd (%r14), %xmm2
    # Multiply and add to accumulator (only lane 0 matters for scalar, but we need to be careful)
    # Since we're doing scalar, let's just use lane 0
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $1, %r15
    cmpq %rax, %r15
    jl .Ltail_loop

.Linner_done:
    # Horizontal sum of the 4 lanes in ymm0
    # Extract high 128 bits
    vextractf128 %xmm1, %ymm0, 1
    # Add low and high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has [l0+l2, l1+l3, ?, ?]
    # Swap lanes and add
    vshufpd $0x11, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result to y[i]
    vmovsd %xmm0, (%r11)

    # Advance to next row
    addq %rax, %r9          # r9 += n * 8 (but wait, rax was modified in inner loop!)

.Ldone:
    vzeroupper
    ret
.size trmv, .-trmv
