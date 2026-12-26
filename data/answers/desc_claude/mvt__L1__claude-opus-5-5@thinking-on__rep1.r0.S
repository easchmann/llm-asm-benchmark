    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    xorq    %r10, %r10              # i = 0

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1   # b = y_2[i]
    vxorpd  %ymm0, %ymm0, %ymm0        # acc = 0
    xorq    %r11, %r11                 # k = 0

    cmpq    %rax, %r11
    jge     .Lvec_done
.Lvec:
    vmovupd (%r9,%r11,8), %ymm2        # A[i][k..k+3]
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0        # acc += A*y_1
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)       # x2[k] += A*b
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec
.Lvec_done:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # low lane = sum

    cmpq    %rdi, %r11
    jge     .Ltail_done
.Ltail:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltail
.Ltail_done:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)       # x1[i] += sum

    leaq    (%r9,%rdi,8), %r9          # next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
