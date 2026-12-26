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

    mov r12, rdi          # r12 = n
    mov rax, r12
    and $-4, rax          # rax = n & ~3

    mov r13, 0            # i = 0

.Louter:
    cmp r13, r12
    jge .Ldone

    # Pointers for this row
    mov r14, rsi          # A row start
    mov r15, rdx          # B row start
    mov r11, r8           # x pointer (working)

    vxorpd ymm2, ymm2, ymm2   # acc_A = 0
    vxorpd ymm3, ymm3, ymm3   # acc_B = 0

    # Vector loop
    mov r10, rax
    shr $2, r10           # r10 = (n & ~3) / 4
    jz .Lno_vec

.Lvec:
    vmovupd ymm0, (r14)
    vmovupd ymm1, (r15)
    vmovupd ymm4, (r11)

    vmulpd ymm5, ymm0, ymm4
    vaddpd ymm2, ymm2, ymm5
    vmulpd ymm5, ymm1, ymm4
    vaddpd ymm3, ymm3, ymm5

    add $32, r14
    add $32, r15
    add $32, r11
    dec r10
    jnz .Lvec

.Lno_vec:
    # Scalar tail
    # r11 should now equal r8 + (n&~3)*8
    # Count = n - (n&~3)
    mov r10, r12
    sub rax, r10          # r10 = n - (n&~3) = number of scalar iterations
    jz .Lno_scalar

.Lscalar:
    movsd xmm0, (r14)     # A[i][j]
    movsd xmm1, (r15)     # B[i][j]
    movsd xmm4, (r11)     # x[j]

    mulsd xmm0, xmm4
    addsd ymm2, xmm0

    mulsd xmm1, xmm4
    addsd ymm3, xmm1

    add $8, r14
    add $8, r15
    add $8, r11
    dec r10
    jnz .Lscalar

.Lno_scalar:
    # Reduce ymm2 and ymm3
    # ymm2: add upper 128 to lower
    vpermq $0x31, ymm2, ymm4   # swap halves? No, let's do it differently.
    # Actually, vpsrldq doesn't work on YMM for 128-bit shift in all assemblers? Let's use:
    # vmovapd ymm4, ymm2
    # vpsrldq ymm4, ymm4, 16  -- but vpsrldq on YMM: only 128-bit operations? 
    # In AVX, vpsrldq operates on 128-bit or 256-bit. For 256-bit, the shift amount applies to each 128-bit lane independently? 
    # No, vpsrldq ymm, ymm, imm is a 256-bit instruction but shifts each 128-bit lane by the same amount.
    # So vpsrldq ymm4, ymm2, 16 would shift both 128-bit lanes right by 16 bytes, which zeroes them out. That's wrong.
    # 
    # Better approach: use vpermq to swap the upper and lower 128-bit parts, then add.
    # vpermq with imm8 = 0x31 gives [elem1, elem0, elem3, elem2] for 256-bit? 
    # Actually, for vpermq on YMM, the immediate specifies which 128-bit chunk goes where.
    # vpermq $0x31, ymm2, ymm4 would put the upper 128 bits into lower and lower into upper.
    # Then vaddpd ymm2, ymm2, ymm4 would add the swapped version, effectively adding upper to lower in both lanes?
    # No, we want to sum all four doubles. Let's do it step by step.

    # Reduce ymm2 (4 doubles):
    # Step 1: add the two pairs within each 128-bit lane, then add the lanes.
    # Or: extract lower and upper 128 bits, add each pair, then add the results.

    # Let's use a simpler reduction:
    # vmovhpd xmm4, ymm2  -> upper 2 doubles in xmm4
    # vmovlpd xmm5, ymm2  -> lower 2 doubles in xmm5
    # vaddpd xmm4, xmm5, xmm4 -> add upper + lower (2 doubles)
    # Then add the two doubles in xmm4.

    # But we need to do this for both ymm2 and ymm3.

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
    mov r10, r12
    shl $3, r10               # r10 = n * 8
    add r10, rsi              # rsi = next row A
    add r10, rdx              # rdx = next row B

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
