    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V calling convention:
    # %rdi = n
    # %rsi = L (const double *)
    # %rdx = x (const double *)
    # %rcx = y (double *)

    # Save n and pointers in caller-saved registers
    movq  %rdi, %r8          # r8 = n
    movq  %rsi, %r9          # r9 = current row pointer in L
    movq  %rdx, %r10         # r10 = x base
    movq  %rcx, %r11         # r11 = y current pointer

    # n >= 1 per problem statement, but guard against n <= 0
    testq %r8, %r8
    jle   .Ldone

    # row stride = n * 8 bytes
    leaq  (%r8, %r8, 7), %r12   # r12 = 8*n (row stride in bytes)

    # i = 0
    xorl  %r13d, %r13d

.Louter:
    # r13 = i, current row index
    # r9   = L + i*8*n (start of row i)
    # r10  = x
    # r11  = y + i*8

    # m = i + 1 = number of elements in the inner dot product
    movq  %r13, %rax
    incq  %rax                  # rax = m

    # Accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # j = 0
    xorl  %r14d, %r14d

    # Pointer helpers for inner loop
    # We'll use r15 as a temporary for addressing

    # Main vectorized inner loop: process 4 doubles at a time
    # while rax >= 4
.Linner_vec:
    cmpq  $4, %rax
    jl    .Linner_tail

    # Address for L[i, j..j+3]: r9 + r14*8
    leaq  (%r9, %r14, 8), %r15
    vmovapd (%r15), %ymm1

    # Address for x[j..j+3]: r10 + r14*8
    leaq  (%r10, %r14, 8), %r15
    vmovapd (%r15), %ymm2

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq  $4, %r14
    subq  $4, %rax

    cmpq  $4, %rax
    jge   .Linner_vec

.Linner_tail:
    # r = rax, 0 <= r < 4
    testq %rax, %rax
    je    .Linner_done

    # Scalar tail: k = 0 .. r-1
    # r14 = j (current column offset)
    # We'll iterate with r15 as k
    xorl  %r15d, %r15d

.Ltail_loop:
    # idx = r14 + r15
    movq  %r14, %r13          # r13 = temp for index
    addq  %r15, %r13          # r13 = r14 + r15

    # Load L[i, idx]
    leaq  (%r9, %r13, 8), %r13
    vmovsd (%r13), %xmm1

    # Load x[idx]
    leaq  (%r10, %r13, 8), %r13
    vmovsd (%r13), %xmm2

    # ymm0[0] += xmm1 * xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq  %r15
    cmpq  %rax, %r15
    jl    .Ltail_loop

.Linner_done:
    # Horizontal sum of 4 doubles in ymm0
    # ymm0 = [l0, l1, l2, l3]
    # Step 1: add low 128 and high 128
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    # xmm0 = [l0+l2, l1+l3, ?, ?]

    # Step 2: sum the two remaining doubles
    # Use vshufpd to swap lanes: [l1+l3, l0+l2]
    vshufpd  $0x11, %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    # xmm0[0] = l0+l1+l2+l3

    # Store to y[i]
    vmovsd %xmm0, (%r11)

    # Advance to next row
    addq  %r12, %r9           # r9 += 8*n
    addq  $8, %r11            # r11 += 8
    incq  %r13                # i++

    cmpq  %r8, %r13
    jl    .Louter

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
