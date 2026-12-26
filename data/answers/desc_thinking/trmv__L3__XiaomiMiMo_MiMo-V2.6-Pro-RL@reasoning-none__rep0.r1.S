.text
.globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    # r8 = i*n
    movq    %r10, %r8
    imulq   %rdi, %r8
    # r9 = &L[i, 0]
    leaq    (%rsi,%r8,8), %r9
    # r11 = i+1 = count for this row
    leaq    1(%r10), %r11

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0     # 4 doubles
    vxorpd  %ymm1, %ymm1, %ymm1     # 4 doubles
    vxorpd  %ymm2, %ymm2, %ymm2     # 2 doubles in xmm
    vxorpd  %ymm3, %ymm3, %ymm3     # unused

    xorq    %rax, %rax              # k = 0

    # Process 8 elements at a time (YMM x 2)
    movq    %r11, %r8
    cmpq    $8, %r8
    jb      .Ltry4

.Lvec8:
    vmovupd (%rdx,%rax,8), %ymm4          # x[k..k+3]
    vmovupd (%r9,%rax,8), %ymm6           # L[i,k..k+3]
    vfmadd231pd %ymm6, %ymm4, %ymm0       # acc0 += L*x

    vmovupd 32(%rdx,%rax,8), %ymm5         # x[k+4..k+7]
    vmovupd 32(%r9,%rax,8), %ymm7          # L[i,k+4..k+7]
    vfmadd231pd %ymm7, %ymm5, %ymm1        # acc1 += L*x

    addq    $8, %rax
    subq    $8, %r8
    cmpq    $8, %r8
    jae     .Lvec8

.Ltry4:
    cmpq    $4, %r8
    jb      .Ltry2

    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm2

    addq    $4, %rax
    subq    $4, %r8

.Ltry2:
    # Process 2 elements (XMM)
    cmpq    $2, %r8
    jb      .Ltry1

    vmovupd (%rdx,%rax,8), %xmm4
    vmovupd (%r9,%rax,8), %xmm6
    vfmadd231pd %xmm6, %xmm4, %xmm2

    addq    $2, %rax
    subq    $2, %r8

.Ltry1:
    # Process remaining 1 element
    testq   %r8, %r8
    jz      .Lrow_reduce

    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm6
    vfmadd231pd %xmm6, %xmm4, %xmm2

.Lrow_reduce:
    # Combine accumulators: ymm0 (4) + ymm1 (4) + ymm2 (4) = 12 doubles
    # Actually ymm2 only has 2 valid from XMM paths but that's fine since we
    # used vxorpd to zero all 4 lanes.

    vaddpd  %ymm1, %ymm0, %ymm0     # ymm0 = 8 doubles
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 = 4 doubles summed with 8

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = 2 doubles summed
    vpermilpd $0x1, %xmm0, %xmm1    # swap
    vaddsd  %xmm1, %xmm0, %xmm0     # sum

    vmovsd  %xmm0, (%rcx,%r10,8)    # y[i] = result

    addq    $1, %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret
