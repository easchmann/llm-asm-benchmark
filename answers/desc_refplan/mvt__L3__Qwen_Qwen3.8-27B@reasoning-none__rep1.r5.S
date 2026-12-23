    .globl mvt
    .type mvt, @function
mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    movq  %rdi, %r15        # n (saved)
    movq  %rdi, %rax
    andq  $-4, %rax         # rax = n & -4 (number of elements in vector part)

    movq  $0, %r10          # i = row index
    movq  %r9, %rbx         # rbx = pointer to A[i*n] (current row)
    movq  %rcx, %r11        # r11 = y_1
    movq  %r8, %r12         # r12 = y_2

    # Precompute 8*n for row stride
    movq  %r15, %r16
    salq  $3, %r16          # r16 = 8*n

1:
    # Broadcast y_2[i]
    leaq  (%r12, %r10, 8), %r13
    vmovsd (%r13), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Zero accumulator
    vxorpd %ymm2, %ymm2, %ymm2

    # Scalar tail accumulator
    vxorpd %xmm6, %xmm6, %xmm6

    # Vector inner loop: j = 0, 4, 8, ... < rax
    movq  $0, %r14
    cmpq  %rax, %r14
    jge   2f

3:
    # A[i][j..j+3]: address = rbx + 8*j
    # y_1[j..j+3]:  address = r11 + 8*j
    # x2[j..j+3]:   address = rdx + 8*j
    vmovupd (%rbx, %r14, 8), %ymm0
    vmovupd (%r11, %r14, 8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    vmovupd (%rdx, %r14, 8), %ymm4
    vmulpd  %ymm3, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx, %r14, 8)

    addq  $32, %r14
    cmpq  %rax, %r14
    jl    3b

2:
    # Scalar tail: j = rax, rax+1, ..., n-1
    movq  %rax, %r14
    cmpq  %r15, %r14
    jge   4f

5:
    leaq  (%rbx, %r14, 8), %r18
    leaq  (%r11, %r14, 8), %r19
    leaq  (%rdx, %r14, 8), %r20

    movsd  (%r18), %xmm0
    movsd  (%r19), %xmm1
    vmulsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm0, %xmm6, %xmm6

    movsd  (%r20), %xmm2
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd  %xmm2, (%r20)

    addq  $1, %r14
    cmpq  %r15, %r14
    jl    5b

4:
    # Add scalar tail to ymm2 lane 0
    vextractf128 $0, %ymm2, %xmm0
    vaddsd   %xmm6, %xmm0, %xmm0
    # Store back to ymm2
    vinsertf128 $0, %xmm0, %ymm2, %ymm2

    # Reduce ymm2: [a,b,c,d] -> a+b+c+d
    vmovapd %ymm2, %ymm4
    vpermq  $0x54, %ymm2, %ymm2    # [c,d,a,b]
    vaddpd  %ymm4, %ymm2, %ymm2    # [a+c, b+d, a+c, b+d]
    vextractf128 $0, %ymm2, %xmm0  # xmm0 = [a+c, b+d]
    
    # Add the two doubles in xmm0: (a+c) + (b+d)
    # xmm0 = [a+c, b+d]
    # We need to extract b+d (upper double) and add to a+c (lower double)
    # Use vmovhlps to get [b+d, b+d, a+c, a+c]? No.
    # Simpler: use vpermilpd or just extract and add.
    # Let's use: 
    #   vpermilpd $1, %xmm0, %xmm1, %xmm1  # xmm1 = [b+d, b+d, b+d, b+d]? No, vpermilpd permutes lanes within 128-bit.
    # For 128-bit double: vpermilpd $1, %xmm0, %xmm1, %xmm1 gives [b+d, b+d, a+c, a+c]? No.
    # vpermilpd $1 means: lane 0 <- lane 1, lane 1 <- lane 0, lane 2 <- lane 2, lane 3 <- lane 3.
    # So xmm0 = [a+c, b+d]. vpermilpd $1 gives [b+d, a+c, ..., ...].
    # Then vaddsd %xmm0, %xmm1, %xmm1 gives [a+c + b+d, ...].

    vpermilpd $1, %xmm0, %xmm1, %xmm1   # xmm1 = [b+d, a+c, ...]
    vaddsd    %xmm0, %xmm1, %xmm1       # xmm1 = [(a+c)+(b+d), ...]

    # x1[i] += sum
    leaq  (%rsi, %r10, 8), %r18
    movsd  (%r18), %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    movsd  %xmm0, (%r18)

    # Advance row pointer
    addq  %r16, %rbx

    incq  %r10
    cmpq  %r15, %r10
    jl    1b

    vzeroupper
    ret
