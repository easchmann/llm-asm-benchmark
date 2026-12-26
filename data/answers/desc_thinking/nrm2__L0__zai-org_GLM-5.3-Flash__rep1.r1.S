# double nrm2(long n, const double *x);
# Computes sqrt(sum of x[i]^2) using AVX.
# File: nrm2.S

    .text
    .globl nrm2
    .type   nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Accumulators: ymm0..ymm3 (4x4 doubles)
    # Scratch:      ymm4..ymm7
    # Scalar tail:  xmm10

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorps   %xmm10, %xmm10

    movq    %rdi, %rdx          # rdx = remaining count
    movq    %rsi, %r11          # r11 = pointer

.Lloop32:
    cmpq    $32, %rdx
    jb      .Lcheck16
    vmovupd    (%r11), %ymm4
    vmovupd  32(%r11), %ymm5
    vmovupd  64(%r11), %ymm6
    vmovupd  96(%r11), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %r11
    subq    $32, %rdx
    jmp     .Lloop32

.Lcheck16:
    cmpq    $16, %rdx
    jb      .Lcheck8
    vmovupd    (%r11), %ymm4
    vmovupd  32(%r11), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %r11
    subq    $16, %rdx

.Lcheck8:
    cmpq    $8, %rdx
    jb      .Ltail
    vmovupd (%r11), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %r11
    subq    $8, %rdx

.Ltail:
    testq   %rdx, %rdx
    je      .Lreduce
    xorl    %eax, %eax
.Ltail_loop:
    movsd   (%r11,%rax,8), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm10
    incq    %rax
    cmpq    %rdx, %rax
    jb      .Ltail_loop

.Lreduce:
    # Fold the four 4-double accumulators into one scalar sum
    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm1, %xmm5
    vextractf128 $1, %ymm2, %xmm6
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    # Horizontal add of the two doubles in xmm0
    vpermilpd $0x1, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    # Add scalar tail sum
    vaddsd  %xmm10, %xmm0, %xmm0
    # sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
