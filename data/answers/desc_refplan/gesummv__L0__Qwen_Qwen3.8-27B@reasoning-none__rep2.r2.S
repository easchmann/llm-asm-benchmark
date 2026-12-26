.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Args: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    push r12
    push r13
    push r14
    push r15

    # Save alpha and beta (they were in xmm0, xmm1; we'll clobber xmm0/xmm1)
    movapd xmm12, xmm0   # alpha
    movapd xmm13, xmm1   # beta

    movq r12, rdi          # r12 = n
    movq rax, r12
    andq $-4, rax          # rax = n & ~3

    movq r13, 0            # i = 0

.Louter:
    cmpq r13, r12
    jge .Ldone

    # Pointers for this row
    movq r14, rsi          # A row start
    movq r15, rdx          # B row start
    movq r11, r8           # x pointer (working)

    vxorpd ymm2, ymm2, ymm2   # acc_A = 0
    vxorpd ymm3, ymm3, ymm3   # acc_B = 0

    # Vector loop
    movq r10, rax
    shrq $2, r10           # r10 = (n & ~3) / 4
    jz .Lno_vec

.Lvec:
    vmovupd ymm0, (r14)
    vmovupd ymm1, (r15)
    vmovupd ymm4, (r11)

    vmulpd ymm5, ymm0, ymm4
    vaddpd ymm2, ymm2, ymm5
    vmulpd ymm5, ymm1, ymm4
    vaddpd ymm3, ymm3, ymm5

    addq $32, r14
    addq $32, r15
    addq $32, r11
    decq r10
    jnz .Lvec

.Lno_vec:
    # Scalar tail
    # r11 should now equal r8 + (n&~3)*8
    # Count = n - (n&~3)
    movq r10, r12
    subq rax, r10          # r10 = n - (n&~3) = number of scalar iterations
    jz .Lno_scalar

.Lscalar:
    movsd xmm0, (r14)     # A[i][j]
    movsd xmm1, (r15)     # B[i][j]
    movsd xmm4, (r11)     # x[j]

    mulsd xmm0, xmm4
    addsd ymm2, xmm0

    mulsd xmm1, xmm4
    addsd ymm3, xmm1

    addq $8, r14
    addq $8, r15
    addq $8, r11
    decq r10
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm2 and ymm3
    # For ymm2:
    vmovhpd xmm4, ymm2
    vmovlpd xmm5, ymm2
    vaddpd xmm4, xmm4, xmm5   # xmm4 = [elem2+elem0, elem3+elem1]
    # Now add the two doubles in xmm4:
    vmovhpd xmm5, xmm4
    vaddpd xmm4, xmm4, xmm5   # xmm4[0] = total sum of ymm2

    # For ymm3:
    vmovhpd xmm0, ymm3
    vmovlpd xmm1, ymm3
    vaddpd xmm0, xmm0, xmm1   # xmm0 = [elem2+elem0, elem3+elem1]
    vmovhpd xmm1, xmm0
    vaddpd xmm0, xmm0, xmm1   # xmm0[0] = total sum of ymm3

    # Store tmp[i] = sum_A
    movsd (rcx, r13, 8), xmm4

    # y[i] = alpha * sum_A + beta * sum_B
    # alpha in xmm12, beta in xmm13
    vmulsd xmm5, xmm4, xmm12  # xmm5 = alpha * sum_A
    vmulsd xmm1, xmm0, xmm13  # xmm1 = beta * sum_B
    vaddsd xmm5, xmm5, xmm1   # xmm5 = alpha*sum_A + beta*sum_B
    movsd (r9, r13, 8), xmm5

    # Advance row pointers
    movq r10, r12
    shlq $3, r10               # r10 = n * 8
    addq r10, rsi              # rsi = next row A
    addq r10, rdx              # rdx = next row B

    incq r13
    jmp .Louter

.Ldone:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    ret

.size gesummv, .-gesummv
