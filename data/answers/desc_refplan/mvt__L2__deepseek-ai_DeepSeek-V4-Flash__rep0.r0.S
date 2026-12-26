.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    testq %rdi, %rdi
    jle .Ldone                 # if n <= 0, nothing to do (though n>=1 per spec)

    # Compute n & -4 for the vector column count
    movq %rdi, %rax
    andq $-4, %rax             # rax = n & ~3 (number of columns in vector loop)

    xorl %r10d, %r10d          # i = 0
.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone                 # if i >= n, exit

    # Clear ymm2 for dot product
    vxorpd %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # vector column loop: j = 0 .. rax-1
    xorl %r11d, %r11d          # j = 0
    cmpq %rax, %r11
    jge .Lscalar_loop          # if rax==0, go directly to scalar

.Lvector_loop:
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4
    # Load y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5
    # ymm4 = A * y_1
    vmulpd %ymm4, %ymm5, %ymm5
    # accumulate into ymm2
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vfmadd231pd %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lscalar_loop:
    # Reduce ymm2: sum the 4 doubles
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm3   # upper 128 bits
    vaddpd %ymm2, %ymm3, %ymm2
    vmovq %xmm2, %xmm0
    vmovq %xmm0, -8(%rsp)     # store to stack (temporary)

    # Scalar tail loop: j = rax .. n-1
.Lscalar_tail:
    cmpq %rdi, %r11
    jge .Lfinish_row

    # sum += A[i][j] * y_1[j]
    movsd (%r9,%r11,8), %xmm4   # A[i][j]
    movsd (%rcx,%r11,8), %xmm5   # y_1[j]
    mulsd %xmm4, %xmm5
    addsd -8(%rsp), %xmm5
    movsd %xmm5, -8(%rsp)

    # x2[j] += A[i][j] * y_2[i]
    movsd (%rdx,%r11,8), %xmm6
    mulsd %xmm4, %xmm3           # xmm3 still has y_2[i] broadcast (from vector part)
    addsd %xmm3, %xmm6
    movsd %xmm6, (%rdx,%r11,8)

    incq %r11
    jmp .Lscalar_tail

.Lfinish_row:
    # x1[i] += scalar sum
    movsd -8(%rsp), %xmm1
    addsd (%rsi,%r10,8), %xmm1
    movsd %xmm1, (%rsi,%r10,8)

    # advance row pointer: r9 += 8*n
    imulq $8, %rdi, %rax        # 8*n (use rax as scratch)
    addq %rax, %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
