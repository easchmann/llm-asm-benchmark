    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbx
    leaq    (,%rdi,8), %rax         # row stride in bytes
    movq    %rdi, %rbx
    andq    $-4, %rbx               # n4 = n & ~3
    movq    %r9, %r11               # current row pointer
    xorq    %r10, %r10              # r = 0

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector dot accumulator
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator
    vbroadcastsd (%r8,%r10,8), %ymm1  # y_2[r]
    xorq    %r9, %r9                # j = 0
    cmpq    %rbx, %r9
    jae     .Ltail

.Lvec:
    vmovupd (%r11,%r9,8), %ymm2             # A[r][j..j+3]
    vmulpd  (%rcx,%r9,8), %ymm2, %ymm3      # * y_1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm3             # A[r][j] * y_2[r]
    vaddpd  (%rdx,%r9,8), %ymm3, %ymm3      # x2[j] + ...
    vmovupd %ymm3, (%rdx,%r9,8)
    addq    $4, %r9
    cmpq    %rbx, %r9
    jb      .Lvec

.Ltail:
    cmpq    %rdi, %r9
    jae     .Lred
    vmovsd  (%r11,%r9,8), %xmm2
    vmulsd  (%rcx,%r9,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rdx,%r9,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r9,8)
    incq    %r9
    jmp     .Ltail

.Lred:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%rsi,%r10,8), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4     # x1[r] + sum
    vmovsd  %xmm4, (%rsi,%r10,8)

    addq    %rax, %r11
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
