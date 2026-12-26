    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    testq   %rdi, %rdi
    jle     .Lret
    pushq   %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx               # vector limit
    xorq    %r10, %r10              # i = 0
    movq    %r9, %r11               # row pointer = A

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1    # y2[i] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0         # dot accumulator
    xorq    %rax, %rax                  # j = 0
    cmpq    %rbx, %rax
    jge     .Lreduce

.Lvec:
    vmovupd (%r11,%rax,8), %ymm2        # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3 # * y1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm3         # * y2[i]
    vaddpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)        # x2[j..] += ...
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    cmpq    %rdi, %rax
    jge     .Lstore

.Ltail:
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rdx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ltail

.Lstore:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)        # x1[i] += dot

    leaq    (%r11,%rdi,8), %r11         # next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    popq    %rbx
    vzeroupper
.Lret:
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
