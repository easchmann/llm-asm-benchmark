    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#  rax = n & -4, r10 = i, r11 = j, r9 walks the rows of A
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    xorq    %r10, %r10              # i = 0
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # dot product accumulator for x1[i]
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] in all lanes
    xorq    %r11, %r11              # j = 0
# vector part: columns j .. n&-4, four at a time
.Lvec:
    cmpq    %r11, %rax
    jbe     .Lreduce                # done when rax <= j
    vmovupd (%r9,%r11,8), %ymm4     # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # acc += A[i][j..] * y_1[j..]
    vmulpd  %ymm4, %ymm3, %ymm5     # A[i][j..] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)    # x2[j..] += A[i][j..] * y_2[i]
    addq    $4, %r11
    jmp     .Lvec
# horizontal reduction of ymm2 into xmm2[0]
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2[0] = sum of the 4 lanes
# scalar part: remaining columns j .. n-1
.Lsc:
    cmpq    %r11, %rdi
    jbe     .Lrowend                # done when n <= j
    vmovsd  (%r9,%r11,8), %xmm4     # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # sum += A[i][j] * y_1[j]
    vmulsd  %xmm4, %xmm3, %xmm5     # A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)    # x2[j] += A[i][j] * y_2[i]
    incq    %r11
    jmp     .Lsc
.Lrowend:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)    # x1[i] += sum
    leaq    (%r9,%rdi,8), %r9       # advance to next row of A
    incq    %r10
    cmpq    %r10, %rdi
    ja      .Lrow                   # loop while i < n
    vzeroupper
    ret
    .size   mvt, .-mvt
