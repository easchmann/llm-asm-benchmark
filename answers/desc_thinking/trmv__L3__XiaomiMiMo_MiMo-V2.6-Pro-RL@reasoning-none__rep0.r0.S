.text
.globl trmv
trmv:
    # System V: n=r8si? Let's just map:
    #   rdi = n
    #   rsi = L
    #   rdx = x
    #   rcx = y
    #
    # We compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]   for i = 0..n-1

    testq   %rdi, %rdi
    jle     .Ldone                 # n <= 0 (won't happen but safe)

    xorl    %r10d, %r10d           # r10 = i (row index)

.Lrow_loop:
    # Compute j = 0..i dot product
    # pointer into L row: rsi + i*n*8 = base for row i
    movq    %r10, %r8
    imulq   %rdi, %r8              # r8 = i*n
    leaq    (%rsi,%r8,8), %r9      # r9 = &L[i,0]

    movq    %r10, %r11
    addq    $1, %r11               # r11 = i+1 = length of row to sum

    # Use YMM accumulators if possible
    vxorpd  %ymm0, %ymm0, %ymm0    # pair 0..3
    vxorpd  %ymm1, %ymm1, %ymm1    # pair 4..7
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r11, %r8              # r8 = remaining count
    xorq    %rax, %rax             # rax = k (column position)

    cmpq    $8, %r8
    jb      .Lrow_tail1

.Lrow_vec8:
    vmovupd (%rdx,%rax,8), %ymm4           # x[k..k+3]
    vmovupd 32(%rdx,%rax,8), %ymm5         # x[k+4..k+7]
    vmovupd (%r9,%rax,8), %ymm6            # L row k..k+3
    vmovupd 32(%r9,%rax,8), %ymm7          # L row k+4..k+7
    vfmadd231pd %ymm6, %ymm4, %ymm0        # acc0 += L*x
    vfmadd231pd %ymm7, %ymm5, %ymm1        # acc1 += L*x
    addq    $8, %rax
    subq    $8, %r8
    cmpq    $8, %r8
    jae     .Lrow_vec8

.Lrow_tail1:
    testq   %r8, %r8
    jz      .Lrow_reduce

.Lrow_vec4:
    cmpq    $4, %r8
    jb      .Lrow_tail2
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm2
    addq    $4, %rax
    subq    $4, %r8
.Lrow_tail2:
    testq   %r8, %r8
    jz      .Lrow_reduce

.Lrow_vec2:
    cmpq    $2, %r8
    jb      .Lrow_tail3
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovhpd 8(%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm6
    vmovhpd 8(%r9,%rax,8), %xmm6, %xmm6
    vfmadd231pd %xmm6, %xmm4, %xmm2
    addq    $2, %rax
    subq    $2, %r8
.Lrow_tail3:
    testq   %r8, %r8
    jz      .Lrow_reduce

    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm6
    vfmadd231pd %xmm6, %xmm4, %xmm2

.Lrow_reduce:
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0

    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx,%r10,8)   # store y[i]

    addq    $1, %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret
