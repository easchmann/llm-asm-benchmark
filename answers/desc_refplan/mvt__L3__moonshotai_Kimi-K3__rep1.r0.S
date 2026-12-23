    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# r10 = i (row), r11 = j (column), rax = n & -4
# r9 advances to the current row of A as rows are processed
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4
    xorl    %r10d, %r10d           # i = 0

.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2    # dot product accumulator for row i
    vbroadcastsd (%r8,%r10,8), %ymm3   # ymm3 = y_2[i] in all lanes
    xorl    %r11d, %r11d           # j = 0

.Lvec:                             # vector part: 4 columns per iteration
    cmpq    %rax, %r11
    jge     .Lreduce
    vmovupd (%r9,%r11,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2    # dot product += A[i][j..] * y_1[j..]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)   # x2[j..] += A[i][j..] * y_2[i]
    addq    $4, %r11
    jmp     .Lvec

.Lreduce:                          # horizontal sum of ymm2 into xmm2 (low)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

.Ltail:                            # scalar part: remaining columns
    cmpq    %rdi, %r11
    jge     .Lrowend
    vmovsd  (%r9,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2    # dot product += A[i][j] * y_1[j]
    vmulsd  %xmm3, %xmm4, %xmm5    # xmm3 low lane holds y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%r11,8)   # x2[j] += A[i][j] * y_2[i]
    incq    %r11
    jmp     .Ltail

.Lrowend:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)   # x1[i] += dot product
    leaq    (%r9,%rdi,8), %r9      # advance to next row of A (8*n bytes)
    incq    %r10
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
