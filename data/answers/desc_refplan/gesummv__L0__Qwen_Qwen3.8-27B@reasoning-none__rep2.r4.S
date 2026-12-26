.text
.globl gesummv
.type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

    # Save the 10 caller-saved general regs we will clobber (rax..r9), plus alpha/beta
    pushq %rax
    pushq %rcx
    pushq %rdx
    pushq %rbx
    pushq %r8
    pushq %r9
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = A base
    movq %rdx, %r14          # r14 = B base
    movq %r8, %r15           # r15 = x base

    movq %r12, %rax
    shlq $3, %rax            # rax = n*8 (row stride in bytes)
    movq %r12, %rcx
    andq $-4, %rcx           # rcx = n & ~3
    shrq $2, %rcx            # rcx = (n&~3)/4  iterations of vector loop

    # Save alpha, beta in xmm4, xmm5 (ymm versions)
    vmovsd %xmm0, %xmm4
    vmovsd %xmm1, %xmm5

    movq $0, %rdi            # rdi = i (outer index)

.Louter:
    cmpq %r12, %rdi
    jge .Ldone

    movq %r12, %r11
    movq %r13, %r8
    movq %r14, %r9
    shlq $3, %r11            # r11 = n*8

    # r8: A row pointer, r9: B row pointer
    # r13: A base (unchanged), r14: B base (unchanged)
    # r15: x base

    vxorpd %ymm0, %ymm0, %ymm0   # acc_A
    vxorpd %ymm1, %ymm1, %ymm1   # acc_B

    # x pointer for vector loads
    movq %r15, %r10          # r10 = x ptr for vector

    # Vector loop: rcx iterations, step 4 doubles = 32 bytes
    movq %rcx, %rax
    jz .Lno_vec

.Lvec:
    vmovupd %ymm2, (%r8)     # A row 4 doubles
    vmovupd %ymm3, (%r9)     # B row 4 doubles
    vmovupd %ymm4, (%r10)    # x 4 doubles

    vmulpd %ymm2, %ymm4, %ymm6   # A*x
    vaddpd %ymm0, %ymm6, %ymm0   # acc_A += A*x

    vmulpd %ymm3, %ymm4, %ymm6   # B*x
    vaddpd %ymm1, %ymm6, %ymm1   # acc_B += B*x

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    decq %rax
    jnz .Lvec

.Lno_vec:
    # Scalar tail: r10 = x ptr at offset (n&~3)*8
    # r8 = A row + (n&~3)*8
    # r9 = B row + (n&~3)*8
    # Count = n - (n&~3)
    movq %r12, %rax
    # r12 = n, need n - (n&~3). We have rcx = (n&~3)/4 before, but we overwrote. Recompute.
    movq %r12, %rax
    andq $-4, %rax
    movq %r12, %rcx
    subq %rax, %rcx          # rcx = n - (n&~3) scalar count
    jz .Lno_scalar

.Lscalar:
    # Load A[i][j], B[i][j], x[j]
    vmovsd %xmm2, (%r8)     # A val
    vmovsd %xmm3, (%r9)     # B val
    vmovsd %xmm4, (%r10)    # x val

    vmulsd %xmm2, %xmm4, %xmm6
    vaddsd %xmm0, %xmm6, %xmm0   # acc_A lower += A*x

    vmulsd %xmm3, %xmm4, %xmm6
    vaddsd %xmm1, %xmm6, %xmm1   # acc_B lower += B*x

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    decq %rcx
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm0 (acc_A) and ymm1 (acc_B) to scalars
    # For ymm0: add upper half (xmm1 of ymm0) to lower
    vmovhpd %xmm0, %ymm0     # xmm0 = upper half of ymm0
    vaddpd %xmm0, %xmm1, %xmm2   # hmm, need care. Let's do:
    # Actually: vmovhpd %xmm0, %ymm0 puts ymm0[127:0] into xmm0
    # Then we want ymm0 lower + xmm0
    # Let me redo this properly.

    # Reduce ymm0:
    # tmp = ymm0 upper (doubles 2,3)
    vmovhpd %xmm0, %ymm0     # xmm0 = [acc_A[2], acc_A[3]]
    vaddpd %xmm0, %xmm1, %xmm3   # no wait, I need ymm0's lower

    # Let me use a different approach:
    # Save ymm0 to two xmm's
    vmovlpd %xmm2, %ymm0     # xmm2 = [acc_A[0], acc_A[1]]
    vmovhpd %xmm3, %ymm0     # xmm3 = [acc_A[2], acc_A[3]]
    vaddpd %xmm2, %xmm3, %xmm2  # xmm2 = [a0+a2, a1+a3]
    vmovhpd %xmm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2  # xmm2[0] = total A

    # Reduce ymm1:
    vmovlpd %xmm4, %ymm1     # xmm4 = [acc_B[0], acc_B[1]]
    vmovhpd %xmm5, %ymm1     # xmm5 = [acc_B[2], acc_B[3]]
    vaddpd %xmm4, %xmm5, %xmm4  # xmm4 = [b0+b2, b1+b3]
    vmovhpd %xmm4, %xmm5
    vaddpd %xmm4, %xmm5, %xmm4  # xmm4[0] = total B

    # Now xmm2[0] = sum_A, xmm4[0] = sum_B
    # xmm6[0] = alpha, xmm7[0] = beta (saved earlier)

    # tmp[i] = sum_A
    movsd %xmm2, (%rcx, %rdi, 8)

    # y[i] = alpha * sum_A + beta * sum_B
    vmulsd %xmm6, %xmm2, %xmm7   # xmm7 = alpha * sum_A
    vmulsd %xmm5, %xmm4, %xmm8   # xmm8 = beta * sum_B  -- but xmm5 is beta, xmm4 is sum_B
    # Wait, I need to be careful with register usage. Let me re-examine.

    # xmm6 = alpha (saved at start)
    # xmm5 = beta (saved at start)
    # xmm2 = sum_A
    # xmm4 = sum_B

    # y[i] = alpha*sum_A + beta*sum_B
    vmulsd %xmm6, %xmm2, %xmm7   # xmm7 = alpha * sum_A
    vmulsd %xmm5, %xmm4, %xmm8   # xmm8 = beta * sum_B
    vaddsd %xmm7, %xmm8, %xmm7   # xmm7 = alpha*sum_A + beta*sum_B
    movsd %xmm7, (%r9, %rdi, 8)

    # Advance row pointers
    addq %r11, %r13          # r13 = A next row
    addq %r11, %r14          # r14 = B next row

    incq %rdi
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r9
    popq %r8
    popq %rbx
    popq %rdx
    popq %rcx
    popq %rax
    ret

.size gesummv, .-gesummv
