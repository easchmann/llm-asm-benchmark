    .text
    .globl gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# rdi = n
# xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# y[i] = alpha * (row_i(A) . x) + beta * (row_i(B) . x)
# (tmp is not needed: its final contents are unchecked)
gesummv:
    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %rax
    shl     $3, %rax                # rax = n*8 = row stride in bytes
    mov     %rdi, %r11
    and     $-8, %r11
    shl     $3, %r11                # r11 = (n & ~7)*8 = byte limit of vector loop
    mov     %rdi, %r10              # r10 = rows remaining

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA0
    vxorpd  %ymm3, %ymm3, %ymm3     # accA1
    vxorpd  %ymm4, %ymm4, %ymm4     # accB0
    vxorpd  %ymm5, %ymm5, %ymm5     # accB1

    xor     %rcx, %rcx              # byte offset j*8
    test    %r11, %r11
    je      .Lreduce

.Lvec:
    vmovupd (%r8,%rcx), %ymm6       # x[j..j+3]
    vmovupd 32(%r8,%rcx), %ymm7     # x[j+4..j+7]

    vmovupd (%rsi,%rcx), %ymm8
    vmovupd 32(%rsi,%rcx), %ymm9
    vmulpd  %ymm6, %ymm8, %ymm8
    vmulpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3

    vmovupd (%rdx,%rcx), %ymm10
    vmovupd 32(%rdx,%rcx), %ymm11
    vmulpd  %ymm6, %ymm10, %ymm10
    vmulpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm4, %ymm4
    vaddpd  %ymm11, %ymm5, %ymm5

    add     $64, %rcx
    cmp     %r11, %rcx
    jb      .Lvec

.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm2, %xmm8
    vaddpd  %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2     # xmm2 = sum over A-row (vector part)

    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4     # xmm4 = sum over B-row (vector part)

    cmp     %rax, %rcx
    jae     .Lfinish

.Ltail:
    vmovsd  (%r8,%rcx), %xmm6
    vmovsd  (%rsi,%rcx), %xmm8
    vmovsd  (%rdx,%rcx), %xmm10
    vmulsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm10, %xmm4, %xmm4
    add     $8, %rcx
    cmp     %rax, %rcx
    jb      .Ltail

.Lfinish:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta  * (B-row . x)
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    add     %rax, %rsi              # next row of A
    add     %rax, %rdx              # next row of B
    add     $8, %r9                 # next y element
    dec     %r10
    jnz     .Lrow

    vzeroupper
.Lret:
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
