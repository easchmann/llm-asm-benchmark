.text
.globl gesummv
.type gesummv, @function
gesummv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r13              # A
    mov %rdx, %r14              # B
    mov %rcx, %r15              # tmp
    mov %r8, %rbx               # x
    mov %r9, %rbp               # y

    vmovsd %xmm0, %xmm8         # alpha
    vmovsd %xmm1, %xmm9         # beta

    xor %r10, %r10              # i = 0

.Li_loop:
    cmp %r12, %r10
    jge .Ldone

    # zero accumulators
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5

    # r11 = n & ~3  (vector end)
    mov %r12, %rax
    and $-4, %rax
    mov %rax, %r11

    xor %r8, %r8                # j = 0

    # if r11 == 0, skip vector loop
    test %r11, %r11
    je .Lscalar_loop

    # vector loop count = r11 / 4
    mov %r11, %rcx
    shr $2, %rcx

.Lvector_loop:
    vmovupd (%rbx,%r8,8), %ymm0   # x[j..j+3]
    vmovupd (%r13,%r8,8), %ymm1   # A[i][j..j+3]
    vmovupd (%r14,%r8,8), %ymm2   # B[i][j..j+3]

    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm4, %ymm4    # sumA += A*x

    vmulpd %ymm0, %ymm2, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5    # sumB += B*x

    add $4, %r8
    dec %rcx
    jne .Lvector_loop

    # reduce vector sums to scalars
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4    # sumA in xmm4[0]

    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5    # sumB in xmm5[0]

.Lscalar_loop:
    cmp %r12, %r8
    jge .Lrow_done

    vmovsd (%rbx,%r8,8), %xmm0     # x[j]
    vmovsd (%r13,%r8,8), %xmm1     # A[i][j]
    vmulsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4     # sumA += A[i][j]*x[j]

    vmovsd (%r14,%r8,8), %xmm2     # B[i][j]
    vmulsd %xmm0, %xmm2, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5     # sumB += B[i][j]*x[j]

    inc %r8
    jmp .Lscalar_loop

.Lrow_done:
    vmovsd %xmm4, (%r15,%r10,8)    # tmp[i] = sumA

    # y[i] = alpha*tmp[i] + beta*sumB
    vmovsd %xmm8, %xmm6
    vmulsd %xmm4, %xmm6, %xmm6     # alpha * sumA

    vmovsd %xmm9, %xmm7
    vmulsd %xmm5, %xmm7, %xmm7     # beta * sumB

    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%rbp,%r10,8)    # y[i] = ...

    inc %r10
    lea (%r13,%r12,8), %r13        # advance to next row of A
    lea (%r14,%r12,8), %r14        # advance to next row of B
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
