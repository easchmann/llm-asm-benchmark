.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Args: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    push r12
    push r13
    push r14
    push r15

    # Save alpha and beta
    movsd -16(%rsp), %xmm12   # alpha (was in xmm0, but we pushed 4 regs = 32 bytes)
    movsd -24(%rsp), %xmm13   # beta

    movq %rdi, %r12          # r12 = n
    movq %r12, %rax
    andq $-4, %rax           # rax = n & ~3

    movq $0, %r13            # i = 0

.Louter:
    cmpq %r13, %r12
    jge .Ldone

    # Pointers for this row
    movq %rsi, %r14          # A row start
    movq %rdx, %r15          # B row start
    movq %r8, %r11           # x pointer (working)

    vxorpd %ymm2, %ymm2, %ymm2   # acc_A = 0
    vxorpd %ymm3, %ymm3, %ymm3   # acc_B = 0

    # Vector loop
    movq %rax, %r10
    shrq $2, %r10           # r10 = (n & ~3) / 4
    jz .Lno_vec

.Lvec:
    vmovupd %ymm0, (%r14)
    vmovupd %ymm1, (%r15)
    vmovupd %ymm4, (%r11)

    vmulpd %ymm5, %ymm0, %ymm4
    vaddpd %ymm2, %ymm2, %ymm5
    vmulpd %ymm5, %ymm1, %ymm4
    vaddpd %ymm3, %ymm3, %ymm5

    addq $32, %r14
    addq $32, %r15
    addq $32, %r11
    decq %r10
    jnz .Lvec

.Lno_vec:
    # Scalar tail
    # r11 should now equal r8 + (n&~3)*8
    # Count = n - (n&~3)
    movq %r12, %r10
    subq %rax, %r10          # r10 = n - (n&~3) = number of scalar iterations
    jz .Lno_scalar

.Lscalar:
    movsd (%r14), %xmm0     # A[i][j]
    movsd (%r15), %xmm1     # B[i][j]
    movsd (%r11), %xmm4     # x[j]

    mulsd %xmm4, %xmm0
    addsd %xmm0, %ymm2

    mulsd %xmm4, %xmm1
    addsd %xmm1, %ymm3

    addq $8, %r14
    addq $8, %r15
    addq $8, %r11
    decq %r10
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm2 and ymm3
    # For ymm2:
    vmovhpd %xmm4, %ymm2
    vmovlpd %xmm5, %ymm2
    vaddpd %xmm4, %xmm4, %xmm5   # xmm4 = [elem2+elem0, elem3+elem1]
    # Now add the two doubles in xmm4:
    vmovhpd %xmm5, %xmm4
    vaddpd %xmm4, %xmm4, %xmm5   # xmm4[0] = total sum of ymm2

    # For ymm3:
    vmovhpd %xmm0, %ymm3
    vmovlpd %xmm1, %ymm3
    vaddpd %xmm0, %xmm0, %xmm1   # xmm0 = [elem2+elem0, elem3+elem1]
    vmovhpd %xmm1, %xmm0
    vaddpd %xmm0, %xmm0, %xmm1   # xmm0[0] = total sum of ymm3

    # Store tmp[i] = sum_A
    movsd %xmm4, (%rcx, %r13, 8)

    # y[i] = alpha * sum_A + beta * sum_B
    # alpha in xmm12, beta in xmm13
    vmulsd %xmm4, %xmm5, %xmm12  # xmm5 = alpha * sum_A
    vmulsd %xmm0, %xmm1, %xmm13  # xmm1 = beta * sum_B
    vaddsd %xmm5, %xmm5, %xmm1   # xmm5 = alpha*sum_A + beta*sum_B
    movsd %xmm5, (%r9, %r13, 8)

    # Advance row pointers
    movq %r12, %r10
    shlq $3, %r10               # r10 = n * 8
    addq %r10, %rsi              # rsi = next row A
    addq %r10, %rdx              # rdx = next row B

    incq %r13
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size gesummv, .-gesummv
