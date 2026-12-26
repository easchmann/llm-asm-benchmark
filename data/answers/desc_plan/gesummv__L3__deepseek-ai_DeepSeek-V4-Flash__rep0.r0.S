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

    # Broadcast alpha and beta to all lanes of ymm0/ymm1 (for scalar use later)
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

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
    movq %rdi, %r14          # r14 = n (loop limit)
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
    movsd (%r10,%r13,8), %xmm5   # A[i][j]
    movsd (%r11,%r13,8), %xmm6   # B[i][j]
    movsd (%r8,%r13,8), %xmm7    # x[j]

    mulsd %xmm7, %xmm5
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm3           # accumulate A part (low lane)
    addsd %xmm6, %xmm4           # accumulate B part (low lane)

    incq %r13
    decq %r14
    jnz .Lscalar_loop

.Lrow_done:
    # Horizontal sum of ymm3 (A·x) -> xmm8
    vextractf128 $1, %ymm3, %xmm8
    vaddpd %xmm3, %xmm8, %xmm8   # sum upper+lower 128-bit halves
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8   # sum lower two lanes

    # Horizontal sum of ymm4 (B·x) -> xmm9
    vextractf128 $1, %ymm4, %xmm9
    vaddpd %xmm4, %xmm9, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9

    # Compute tmp[i] = alpha * (A·x)
    vmovsd %xmm0, %xmm0, %xmm0    # alpha (scalar)
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%rcx,%r12,8)    # tmp[i] = alpha*dotA

    # Compute y[i] = tmp[i] + beta * (B·x)
    mulsd %xmm1, %xmm9            # beta * dotB (uses xmm1, beta)
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r9,%r12,8)     # y[i] = tmp[i] + beta*dotB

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
