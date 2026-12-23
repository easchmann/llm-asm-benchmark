    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n (>=1), rsi = x ; returns sqrt(sum x[i]^2) in xmm0

    vmovapd .Lzero(%rip), %ymm11      # zero acc0
    vmovapd .Lzero(%rip), %ymm12      # zero acc1
    # waste: actually just vpxorpd works; keep it simple:
    # (we'll just use vpxorpd below.)

    # Reset accumulators cleanly:
    vpxorpd %ymm11, %ymm11, %ymm11
    vpxorpd %ymm12, %ymm12, %ymm12

    movq    %rdi, %rdx
    shrq    $3, %rdx                  # blocks = n / 8
    andq    $7, %rdi                  # tail = n % 8

    testq   %rdx, %rdx
    jz      .L_tail

.L_loop8:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm12, %ymm12

    addq    $64, %rsi
    decq    %rdx
    jnz     .L_loop8

.L_tail:
    # handle remaining 0..7 doubles
    xorl    %ecx, %ecx
.L_tail_loop:
    cmpq    %rcx, %rdi
    je      .L_done
    vmovsd  (%rsi, %rcx, 8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11
    incq    %rcx
    jmp     .L_tail_loop

.L_done:
    vaddpd  %ymm12, %ymm11, %ymm11

    vextractf128 $1, %ymm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11    # scalar in xmm11[0]

    vsqrtsd %xmm11, %xmm11, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2

    .section .rodata
    .align 32
.Lzero:
    .quad 0,0,0,0,0,0,0,0
