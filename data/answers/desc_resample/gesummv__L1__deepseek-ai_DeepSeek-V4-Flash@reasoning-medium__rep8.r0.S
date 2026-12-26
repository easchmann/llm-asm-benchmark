# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# System V AMD64 calling convention.
# Compute: tmp[i] = sum_j A[i][j]*x[j]; y[i] = alpha*tmp[i] + beta * (sum_j B[i][j]*x[j])

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved where needed
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = B
    movq %rcx, %r14          # r14 = tmp
    movq %r9, %r15           # r15 = y
    movq %rdi, %r10          # r10 = n
    # r8 holds x pointer; keep it there.

    # Save alpha and beta in high registers
    vmovapd %xmm0, %xmm12    # xmm12 = alpha
    vmovapd %xmm1, %xmm13    # xmm13 = beta

    # if n <= 0, return (not strictly required)
    testq %r10, %r10
    jle .Lreturn

    xorl %ebx, %ebx          # i = 0

.Lrow_loop:
    cmpq %r10, %rbx          # if i >= n, done
    jge .Lreturn

    # Compute row pointers: offset = i * n
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r12,%rax,8), %rsi # rsi = &A[i][0]
    leaq (%r13,%rax,8), %rdx # rdx = &B[i][0]

    # Vector loop setup
    xorl %r11d, %r11d        # j = 0
    movq %r10, %r9
    shrq $2, %r9             # r9 = n/4 (vector count)
    movq %r10, %rcx
    andq $3, %rcx            # rcx = n%4 (remainder)

    # Zero accumulators for vector part
    vxorpd %ymm0, %ymm0, %ymm0   # sumA_vec = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB_vec = 0

    testq %r9, %r9
    jz .Lvec_done

.Lvec_loop:
    vmovupd (%r8,%r11,8), %ymm2   # load x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm3   # load A[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm4   # load B[i][j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0  # ymm0 += A * x
    vfmadd231pd %ymm2, %ymm4, %ymm1  # ymm1 += B * x
    addq $4, %r11
    decq %r9
    jnz .Lvec_loop

.Lvec_done:
    # Reduce ymm0 to scalar sumA in xmm0
    vextractf128 $1, %ymm0, %xmm2   # high half
    vaddpd %xmm2, %xmm0, %xmm0       # low + high
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal add

    # Reduce ymm1 to scalar sumB in xmm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Handle remainder columns
    testq %rcx, %rcx
    jz .Lstore               # no remainder, skip scalar loop

    # Scalar remainder accumulators
    vxorpd %xmm5, %xmm5, %xmm5   # sumA_rem = 0
    vxorpd %xmm6, %xmm6, %xmm6   # sumB_rem = 0

.Lrem_loop:
    vmovsd (%r8,%r11,8), %xmm2   # x[j]
    vmovsd (%rsi,%r11,8), %xmm3   # A[i][j]
    vmovsd (%rdx,%r11,8), %xmm4   # B[i][j]
    vfmadd231sd %xmm2, %xmm3, %xmm5   # sumA_rem += A * x
    vfmadd231sd %xmm2, %xmm4, %xmm6   # sumB_rem += B * x
    incq %r11
    decq %rcx
    jnz .Lrem_loop

    # Add remainder sums to vector sums
    vaddsd %xmm5, %xmm0, %xmm0
    vaddsd %xmm6, %xmm1, %xmm1

.Lstore:
    # tmp[i] = sumA_total (low 64 bits of xmm0)
    vmovsd %xmm0, (%r14,%rbx,8)

    # y[i] = alpha * tmp[i] + beta * sumB_total
    vmovsd %xmm0, %xmm2          # xmm2 = sumA
    vmulsd %xmm12, %xmm2, %xmm2  # xmm2 = alpha * sumA
    vfmadd231sd %xmm13, %xmm1, %xmm2  # xmm2 += beta * sumB
    vmovsd %xmm2, (%r15,%rbx,8)  # y[i] = result

    incq %rbx
    jmp .Lrow_loop

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
