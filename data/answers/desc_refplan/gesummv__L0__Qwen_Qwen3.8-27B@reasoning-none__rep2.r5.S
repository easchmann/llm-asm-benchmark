.text
.globl gesummv
.type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = A base
    movq %rdx, %r14          # r14 = B base
    movq %rcx, %r15          # r15 = tmp
    movq %r8, %r16           # r16 = x base
    movq %r9, %r17           # r17 = y base

    # Save alpha, beta in xmm2, xmm3
    movsd %xmm0, %xmm2       # xmm2 = alpha
    movsd %xmm1, %xmm3       # xmm3 = beta

    # Compute row stride
    movq %r12, %rax
    shlq $3, %rax            # rax = n*8

    # Compute number of 4-double vector iterations
    movq %r12, %rcx
    andq $-4, %rcx           # rcx = n & ~3
    shrq $2, %rcx            # rcx = (n&~3)/4

    movq $0, %rdi            # rdi = i (outer loop counter)

.Louter:
    cmpq %r12, %rdi
    jge .Ldone

    # Initialize row pointers
    movq %r13, %r8           # r8 = A row start
    movq %r14, %r9           # r9 = B row start
    movq %r16, %r10          # r10 = x start

    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = acc_A
    vxorpd %ymm1, %ymm1, %ymm1   # ymm1 = acc_B

    # Vector loop
    movq %rcx, %rax
    jz .Lno_vec

.Lvec:
    vmovupd %ymm4, (%r8)     # A row 4 doubles
    vmovupd %ymm5, (%r9)     # B row 4 doubles
    vmovupd %ymm6, (%r10)    # x 4 doubles

    vmulpd %ymm4, %ymm6, %ymm7   # A*x
    vaddpd %ymm0, %ymm7, %ymm0   # acc_A += A*x

    vmulpd %ymm5, %ymm6, %ymm7   # B*x
    vaddpd %ymm1, %ymm7, %ymm1   # acc_B += B*x

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    decq %rax
    jnz .Lvec

.Lno_vec:
    # Scalar tail
    movq %r12, %rax
    andq $-4, %rax           # rax = n & ~3
    movq %r12, %rcx
    subq %rax, %rcx          # rcx = n - (n&~3) = scalar count
    jz .Lno_scalar

.Lscalar:
    vmovsd %xmm4, (%r8)      # A val
    vmovsd %xmm5, (%r9)      # B val
    vmovsd %xmm6, (%r10)     # x val

    vmulsd %xmm4, %xmm6, %xmm7
    vaddsd %xmm0, %xmm7, %xmm0   # acc_A lower += A*x

    vmulsd %xmm5, %xmm6, %xmm7
    vaddsd %xmm1, %xmm7, %xmm1   # acc_B lower += B*x

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    decq %rcx
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm0 (acc_A) to scalar in xmm4
    vmovlpd %xmm4, %ymm0     # xmm4 = [acc_A[0], acc_A[1]]
    vmovhpd %xmm5, %ymm0     # xmm5 = [acc_A[2], acc_A[3]]
    vaddpd %xmm4, %xmm5, %xmm4  # xmm4 = [a0+a2, a1+a3]
    vmovhpd %xmm4, %xmm5
    vaddpd %xmm4, %xmm5, %xmm4  # xmm4[0] = total A

    # Reduce ymm1 (acc_B) to scalar in xmm6
    vmovlpd %xmm6, %ymm1     # xmm6 = [acc_B[0], acc_B[1]]
    vmovhpd %xmm7, %ymm1     # xmm7 = [acc_B[2], acc_B[3]]
    vaddpd %xmm6, %xmm7, %xmm6  # xmm6 = [b0+b2, b1+b3]
    vmovhpd %xmm6, %xmm7
    vaddpd %xmm6, %xmm7, %xmm6  # xmm6[0] = total B

    # tmp[i] = sum_A
    movsd %xmm4, (%r15, %rdi, 8)

    # y[i] = alpha * sum_A + beta * sum_B
    vmulsd %xmm2, %xmm4, %xmm7   # xmm7 = alpha * sum_A
    vmulsd %xmm3, %xmm6, %xmm8   # xmm8 = beta * sum_B
    vaddsd %xmm7, %xmm8, %xmm7   # xmm7 = alpha*sum_A + beta*sum_B
    movsd %xmm7, (%r17, %rdi, 8)

    # Advance row pointers
    addq %rax, %r13          # r13 = A next row (rax was overwritten, recompute)
    # Wait, rax was used in scalar tail. Let me recompute.
    # Actually, I need n*8 again. Let me use a different approach.
    # r12 = n, so n*8 = r12 * 8
    leaq (%r12, %r12, 7), %rax  # no, that's 8*n? No, r12*8
    # Actually, let's just use:
    movq %r12, %rax
    shlq $3, %rax            # rax = n*8
    addq %rax, %r13
    addq %rax, %r14

    incq %rdi
    jmp .Louter

.Ldone:
    vzeroupper
    ret

.size gesummv, .-gesummv
