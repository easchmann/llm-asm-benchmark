    .globl mvt
    .type mvt, @function
mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    movq  %rdi, %r15        # n (saved)
    movq  %rdi, %rax
    andq  $-4, %rax         # rax = n & -4 (number of elements in vector part)

    movq  $0, %r10          # i = row index
    movq  %r9, %rbx         # rbx = pointer to A[i* n] (current row)
    movq  %rcx, %r11        # r11 = y_1
    movq  %r8, %r12         # r12 = y_2

    # Precompute 8*n for row stride
    movq  %r15, %r16
    movq  $8, %r17
    imulq %r17, %r16        # r16 = 8*n

1:
    # Broadcast y_2[i]
    leaq  (%r12, %r10, 8), %r13
    vmovsd (%r13), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Zero accumulator
    vzeroall %ymm2
    vzeroall %xmm6           # scalar tail accumulator (lane 0)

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
    # ymm2 lane 0 = ymm2 lane 0 + xmm6 lane 0
    # Put scalar tail into a ymm and add only to lane 0
    # Simpler: extract ymm2 lane 0, add scalar, put back
    vextractf128 $0, %ymm2, %xmm0
    vextractpd  $0, %xmm0, %xmm1
    vaddsd  %xmm6, %xmm1, %xmm1
    vinsertpd $0, %xmm1, %xmm0, %xmm0
    vinsertf128 $0, %xmm0, %ymm2, %ymm2

    # Reduce ymm2: [a,b,c,d] -> a+b+c+d
    vmovapd %ymm2, %ymm4
    vpermq  $0x54, %ymm2, %ymm2    # [c,d,a,b]
    vaddpd  %ymm4, %ymm2, %ymm2    # [a+c, b+d, a+c, b+d]
    vextractf128 $0, %ymm2, %xmm0  # [a+c, b+d]
    vunpcklpd $1, %xmm0, %xmm1     # [b+d, b+d]
    vaddpd  %xmm0, %xmm1, %xmm0    # [a+b+c+d, a+b+c+d]

    # x1[i] += sum
    leaq  (%rsi, %r10, 8), %r18
    movsd  (%r18), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd  %xmm1, (%r18)

    # Advance row pointer
    addq  %r16, %rbx

    incq  %r10
    cmpq  %r15, %r10
    jl    1b

    vzeroupper
    ret
