    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # RDI = n, RSI = x, RDX = y
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8
    andq    $-16, %r8               # n rounded down to a multiple of 16
    movq    %rdi, %r9
    andq    $-4, %r9                # n rounded down to a multiple of 4

    .p2align 4
.Lloop16:
    cmpq    %r8, %rcx
    jae     .Lloop16_done

    vmovupd   (%rsi,%rcx,8), %ymm4
    vmovupd   (%rdx,%rcx,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi,%rcx,8), %ymm4
    vmovupd 64(%rdx,%rcx,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi,%rcx,8), %ymm4
    vmovupd 96(%rdx,%rcx,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3

    addq    $16, %rcx
    jmp     .Lloop16

.Lloop16_done:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    .p2align 4
.Lloop4:
    cmpq    %r9, %rcx
    jae     .Lloop4_done

    vmovupd (%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lloop4

.Lloop4_done:
    # Reduce the four vector lanes to one scalar double.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vpermilpd    $1, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0

    .p2align 4
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
