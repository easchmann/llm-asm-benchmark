.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    testq %rdi, %rdi
    jle .Ldone

    # vector count = n & -4
    movq %rdi, %rax
    andq $-4, %rax

    xorl %r10d, %r10d          # i = 0

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # zero ymm2 accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # vector loop j = 0 .. rax-1
    xorl %r11d, %r11d
    cmpq %rax, %r11
    jge .Lscalar_prepare

.Lvector_loop:
    # load A row segment
    vmovupd (%r9,%r11,8), %ymm4

    # ymm5 = A * y_1[j]
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j] += A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm3, %ymm6   # A * broadcast
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lscalar_prepare:
    # reduce ymm2: high + low
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm0        # sum in xmm0 low double

    # scalar tail: j = rax .. n-1
.Lscalar_tail:
    cmpq %rdi, %r11
    jge .Lfinish_row

    movsd (%r9,%r11,8), %xmm4   # A[i][j]
    # sum += A*y_1[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0

    # x2[j] += A*y_2[i]
    mulsd (%r8,%r10,8), %xmm4
    addsd (%rdx,%r11,8), %xmm4
    movsd %xmm4, (%rdx,%r11,8)

    incq %r11
    jmp .Lscalar_tail

.Lfinish_row:
    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # advance row pointer
    movq %rdi, %rax
    shlq $3, %rax
    addq %rax, %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
