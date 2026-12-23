.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    testq %rdi, %rdi
    jle .Ldone                 # n <= 0 (shouldn't happen, but safe)

    # Compute vector column count = n & -4
    movq %rdi, %rax
    andq $-4, %rax             # rax = number of columns in vector loop

    xorl %r10d, %r10d          # i = 0

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # Clear ymm2 (dot product accumulator)
    vxorpd %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Vector column loop: j = 0 .. rax-1
    xorl %r11d, %r11d          # j = 0
    cmpq %rax, %r11
    jge .Lscalar_loop_prepare  # if no vector columns, go to scalar

.Lvector_loop:
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4

    # ymm5 = A * y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vfmadd231pd %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lscalar_loop_prepare:
    # Reduce ymm2: sum across 4 lanes -> scalar in xmm0
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm6
    vaddpd %ymm2, %ymm6, %ymm2
    vmovq %xmm2, %xmm0         # first double is the sum

    # Scalar tail loop: j = rax .. n-1
.Lscalar_tail:
    cmpq %rdi, %r11
    jge .Lfinish_row

    # Load A[i][j]
    movsd (%r9,%r11,8), %xmm4

    # sum += A[i][j] * y_1[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm0, %xmm5
    movsd %xmm5, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    movsd (%rdx,%r11,8), %xmm6
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm6
    movsd %xmm6, (%rdx,%r11,8)

    incq %r11
    jmp .Lscalar_tail

.Lfinish_row:
    # x1[i] += sum
    movsd %xmm0, %xmm1
    addsd (%rsi,%r10,8), %xmm1
    movsd %xmm1, (%rsi,%r10,8)

    # advance row pointer r9 += 8*n
    movq %rdi, %rax
    shlq $3, %rax              # 8*n
    addq %rax, %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
