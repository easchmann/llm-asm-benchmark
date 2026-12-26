.globl gesummv
.text

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # trivial exit if n == 0 (not needed as n>=1, but safe)
    testq %rdi, %rdi
    jz  1f

    movq %rdi, %r10           # r10 = i = 0
    movq %rdi, %rax
    andq $-4, %rax            # rax = n & ~3  (#columns for vector loop)

    xor %r10, %r10            # i = 0
.Lrow_loop:
    vxorpd %ymm2, %ymm2, %ymm2   # sumA
    vxorpd %ymm3, %ymm3, %ymm3   # sumB

    xor %r11, %r11            # j = 0
    # vector part (j < rax)
    cmpq %rax, %r11
    jge .Lscalar

.Lvector_loop:
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r11
    cmpq %rax, %r11
    jl .Lvector_loop

.Lscalar:
    # scalar remainder
    cmpq %rdi, %r11
    jge .Lreduce

.Lscalar_loop:
    movsd (%r8,%r11,8), %xmm4
    movsd (%rsi,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2          # add scalar A-term to lower lane of ymm2

    movsd (%rdx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3

    incq %r11
    cmpq %rdi, %r11
    jl .Lscalar_loop

.Lreduce:
    # horizontal reduce ymm2 -> xmm2 (A sum)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2     # xmm2[0] = sumA

    # reduce ymm3 -> xmm3 (B sum)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3     # xmm3[0] = sumB

    # store tmp[i] = sumA
    movsd %xmm2, (%rcx,%r10,8)

    # compute y[i] = alpha * sumA + beta * sumB
    mulsd %xmm0, %xmm2
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r10,8)

    # advance row pointers by n * 8
    leaq (%rsi,%rdi,8), %rsi
    leaq (%rdx,%rdi,8), %rdx

    incq %r10
    cmpq %rdi, %r10
    jl .Lrow_loop

    vzeroupper
1:
    ret
