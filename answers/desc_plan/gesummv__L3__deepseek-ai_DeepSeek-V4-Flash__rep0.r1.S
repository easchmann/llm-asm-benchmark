.text
.globl gesummv

# void gesummv(long n, double alpha, double beta, 
#              const double *A, const double *B, 
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Compute row stride in bytes = n * 8
    movq %rdi, %rbp          # rbp = n
    shlq $3, %rbp            # rbp = n * 8 (bytes per row)

    # Initialize row index i = 0 in r12
    xorl %r12d, %r12d

    # Keep alpha in xmm8 and beta in xmm9 (scalar, preserved)
    vmovsd %xmm0, %xmm8, %xmm8
    vmovsd %xmm1, %xmm9, %xmm9

    # Outer loop over rows
.Lrow_loop:
    cmpq %rdi, %r12
    jge .Ldone

    # Compute row pointers for A and B
    movq %rsi, %r10          # r10 = A + i*row_stride
    movq %rdx, %r11          # r11 = B + i*row_stride
    movq %rbp, %rax          # rax = row_stride
    imulq %r12, %rax         # rax = i * row_stride
    addq %rax, %r10
    addq %rax, %r11

    # Initialize vector accumulators to zero
    vxorpd %ymm3, %ymm3, %ymm3   # A·x accumulator
    vxorpd %ymm4, %ymm4, %ymm4   # B·x accumulator

    # Inner loop over columns j, vector part (4 doubles at a time)
    xorl %r13d, %r13d        # j = 0
    movq %rdi, %r14          # r14 = n (remaining count)
    
    # Check if n >= 4
    cmpq $4, %r14
    jl .Ltail

.Lvector_loop:
    # Process 4 columns: j..j+3
    vmovupd (%r10,%r13,8), %ymm5      # A[i][j..j+3]
    vmovupd (%r11,%r13,8), %ymm6      # B[i][j..j+3]
    vmovupd (%r8,%r13,8), %ymm7       # x[j..j+3]

    # FMA: ymm3 += A*x, ymm4 += B*x
    vfmadd231pd %ymm5, %ymm7, %ymm3
    vfmadd231pd %ymm6, %ymm7, %ymm4

    addq $4, %r13
    subq $4, %r14
    cmpq $4, %r14
    jge .Lvector_loop

.Ltail:
    # Process remaining columns (0..3) with scalar operations
    testq %r14, %r14
    jz .Lrow_done

.Lscalar_loop:
    # Load A[i][j], B[i][j], x[j]
    movsd (%r10,%r13,8), %xmm5   # A[i][j]
    movsd (%r11,%r13,8), %xmm6   # B[i][j]
    movsd (%r8,%r13,8), %xmm7    # x[j]

    # Accumulate into the low lanes of ymm3/ymm4 using addsd
    # (the upper lanes contain garbage but we only use low lane for scalar)
    mulsd %xmm7, %xmm5           # A*x
    mulsd %xmm7, %xmm6           # B*x
    addsd %xmm5, %xmm3           # add to low lane of ymm3
    addsd %xmm6, %xmm4           # add to low lane of ymm4

    incq %r13
    decq %r14
    jnz .Lscalar_loop

.Lrow_done:
    # Horizontal sum of ymm3 (A·x) -> scalar in xmm10
    # First, zero out the upper lanes that may have garbage
    vxorpd %xmm10, %xmm10, %xmm10
    vmovsd %xmm3, %xmm10, %xmm10   # get low lane of ymm3
    
    # Full horizontal sum of ymm3 (which should have all valid accumulations)
    vextractf128 $1, %ymm3, %xmm11
    vaddpd %xmm3, %xmm11, %xmm11   # sum upper+lower 128-bit halves
    vunpckhpd %xmm11, %xmm11, %xmm12
    vaddsd %xmm12, %xmm11, %xmm10  # final scalar sum of A·x

    # Horizontal sum of ymm4 (B·x) -> scalar in xmm13
    vextractf128 $1, %ymm4, %xmm13
    vaddpd %xmm4, %xmm13, %xmm13
    vunpckhpd %xmm13, %xmm13, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13  # final scalar sum of B·x

    # Compute tmp[i] = alpha * (A·x)
    vmulsd %xmm8, %xmm10, %xmm15  # alpha * dotA
    movsd %xmm15, (%rcx,%r12,8)   # tmp[i] = alpha*dotA

    # Compute y[i] = tmp[i] + beta * (B·x)
    vmulsd %xmm9, %xmm13, %xmm13  # beta * dotB
    vaddsd %xmm15, %xmm13, %xmm13 # tmp[i] + beta*dotB
    movsd %xmm13, (%r9,%r12,8)    # y[i]

    # Advance to next row
    incq %r12
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
