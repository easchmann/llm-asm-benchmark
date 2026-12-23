.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Args: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
    push r12
    push r13
    push r14
    push r15

    vmovapd ymm6, xmm0    # ymm6 = alpha
    vmovapd ymm7, xmm1    # ymm7 = beta

    mov r12, rdi          # r12 = n
    mov rax, r12
    and rax, -4           # rax = n & ~3

    mov r13, 0            # i = 0

.Louter:
    cmp r13, r12
    jge .Ldone

    # Pointers for this row
    mov r14, rsi          # A row start
    mov r15, rdx          # B row start
    mov r11, r8           # x pointer (working)

    vzeroaps ymm2         # acc_A
    vzeroaps ymm3         # acc_B

    # Vector loop
    mov r10, rax
    shr r10, 2
    jz .Lno_vec

.Lvec:
    vmovupd ymm0, (r14)
    vmovupd ymm1, (r15)
    vmovupd ymm4, (r11)

    vmulpd ymm5, ymm0, ymm4
    vaddpd ymm2, ymm2, ymm5
    vmulpd ymm5, ymm1, ymm4
    vaddpd ymm3, ymm3, ymm5

    add r14, 32
    add r15, 32
    add r11, 32
    dec r10
    jnz .Lvec

.Lno_vec:
    # Scalar tail
    # r11 should now equal r8 + (n&~3)*8
    # Process columns from (n&~3) to n-1
    # Count = n - (n&~3)
    mov r10, r12
    mov rax2, rax         # Can't in AT&T; use different reg
    # rax already holds n&~3 from before, but we may have clobbered it? No, rax is still set.
    # Actually rax still = n & ~3
    sub r10, rax          # r10 = n - (n&~3) = number of scalar iterations
    jz .Lno_scalar

.Lscalar:
    movsd xmm0, (r14)     # A[i][j]
    movsd xmm1, (r15)     # B[i][j]
    movsd xmm4, (r11)     # x[j]

    mulsd xmm0, xmm4
    addsd ymm2, xmm0

    mulsd xmm1, xmm4
    addsd ymm3, xmm1

    add r14, 8
    add r15, 8
    add r11, 8
    dec r10
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm2 and ymm3
    # ymm2: add upper 128 to lower
    vmovapd ymm4, ymm2
    vpsrldq ymm4, ymm4, 16
    vaddpd ymm2, ymm2, ymm4

    vmovapd ymm5, ymm3
    vpsrldq ymm5, ymm5, 16
    vaddpd ymm3, ymm3, ymm5

    # Add lanes of ymm2
    vmovlpd xmm0, ymm2
    vmovhpd xmm1, ymm2
    vaddpd xmm0, xmm0, xmm1
    # xmm0[0] = sum_A

    # Add lanes of ymm3
    vmovlpd xmm2, ymm3
    vmovhpd xmm3, ymm3
    vaddpd xmm2, xmm2, xmm3
    # xmm2[0] = sum_B

    # Store tmp[i]
    movsd (rcx, r13, 8), xmm0

    # y[i] = alpha * sum_A + beta * sum_B
    # ymm6 = alpha, ymm7 = beta
    vmulsd xmm4, xmm0, ymm6    # xmm4 = alpha * sum_A (but ymm6 is 256-bit, vmulsd needs xmm/m64)
    
    # Can't use ymm with vmulsd. Use:
    movapd xmm4, ymm6          # lower 128 of ymm6 (alpha in both lanes)
    vmulsd xmm4, xmm4, xmm0    # xmm4 = alpha * sum_A

    movapd xmm5, ymm7          # lower 128 of ymm7 (beta in both lanes)
    vmulsd xmm5, xmm5, xmm2    # xmm5 = beta * sum_B

    vaddsd xmm4, xmm4, xmm5    # xmm4 = alpha*sum_A + beta*sum_B
    movsd (r9, r13, 8), xmm4

    # Advance row pointers
    mov r10, r12
    shl r10, 3
    add rsi, r10
    add rdx, r10

    inc r13
    jmp .Louter

.Ldone:
    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    ret

.size gesummv, .-gesummv
