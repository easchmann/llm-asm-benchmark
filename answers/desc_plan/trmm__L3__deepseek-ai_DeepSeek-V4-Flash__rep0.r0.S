    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping:
    #   m   -> %rdi
    #   n   -> %rsi
    #   alpha-> %xmm0
    #   A   -> %rdx
    #   B   -> %rcx

    # Save loop constants
    movq %rdi, %r13          # m
    movq %rsi, %r12          # n

    # Broadcast alpha into %xmm15 (for later scalar multiply)
    vbroadcastsd %xmm0, %ymm15

    # Outer loop over columns j = 0 .. n-1
    xorl %r15d, %r15d        # j = 0
.Lcol_loop:
    cmpq %r12, %r15
    jge .Ldone

    # For this column j, process rows i = m-1 down to 0
    movq %r13, %r8
    decq %r8                 # i = m-1
.Lrow_loop:
    cmpq $-1, %r8
    jl .Lnext_col

    # Compute B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
    # Current row index i = %r8
    movq %r8, %r9
    incq %r9                 # k = i+1

    # If k >= m, no update needed (only diagonal term)
    cmpq %r13, %r9
    jge .Ljust_scale

    # Address of B[i][j] = B + (i*n + j)*8
    movq %r8, %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %r10     # r10 = &B[i][j]

    # Load current B[i][j] scarlar into %xmm14
    movsd (%r10), %xmm14

    # Address A[k][i] = A + (k*m + i)*8, for k=i+1
    #   pA = A + ((i+1)*m + i)*8
    movq %r8, %rax
    incq %rax                # i+1
    imulq %r13, %rax
    addq %r8, %rax
    leaq (%rdx,%rax,8), %r11     # pA

    # Address B[k][j] = B + (k*n + j)*8, for k=i+1
    #   pB = B + ((i+1)*n + j)*8
    movq %r9, %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %r10     # pB (reuse r10)

    # Initialize ymm1 accumulator with 0
    vxorpd %ymm1, %ymm1, %ymm1

    # Vectorized loop: while (m - k >= 4)
    # Remaining count = m - k
    movq %r13, %rbp
    subq %r9, %rbp           # remaining = m - k
    cmpq $4, %rbp
    jl .Lscalar_remainder

    # AVX loop with 4 doubles per iteration
.Lvec_loop:
    # Load 4 doubles from A (pA) and B (pB)
    vmovupd (%r11), %ymm2
    vmovupd (%r10), %ymm3

    # Accumulate: ymm1 += ymm2 * ymm3
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    # Advance pointers: pA += 32 bytes, pB += 32*n bytes
    addq $32, %r11
    movq %r12, %rax
    shlq $5, %rax            # 32*n bytes
    addq %rax, %r10

    # k += 4
    addq $4, %r9
    movq %r13, %rbp
    subq %r9, %rbp
    cmpq $4, %rbp
    jge .Lvec_loop

.Lscalar_remainder:
    # Scalar remainder: while (k < m)
    cmpq %r13, %r9
    jge .Lafter_scalar

.Lscalar_loop:
    # load A[k][i] and B[k][j]
    movsd (%r11), %xmm2
    movsd (%r10), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    # next k
    incq %r9
    addq $8, %r11
    movq %r12, %rax
    shlq $3, %rax            # 8*n bytes
    addq %rax, %r10
    cmpq %r13, %r9
    jl .Lscalar_loop

.Lafter_scalar:
    # Convert vector accumulator ymm1 to scalar sum (lower lane sum)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # horizontal add on lower 128

    # Now xmm1[0] = sum from vector part
    # Add original B[i][j] (stored in xmm14)
    vaddsd %xmm14, %xmm1, %xmm1

    # Multiply by alpha (broadcast in ymm15, but scalar from xmm15)
    vmulsd %xmm15, %xmm1, %xmm1

    # Store back to B[i][j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %r10
    movsd %xmm1, (%r10)

    jmp .Lrow_next

.Ljust_scale:
    # If k >= m, only B[i][j] *= alpha
    # Compute &B[i][j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r15, %rax
    leaq (%rcx,%rax,8), %r10
    movsd (%r10), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    movsd %xmm1, (%r10)

.Lrow_next:
    decq %r8                 # i--
    jmp .Lrow_loop

.Lnext_col:
    incq %r15                # j++
    jmp .Lcol_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
