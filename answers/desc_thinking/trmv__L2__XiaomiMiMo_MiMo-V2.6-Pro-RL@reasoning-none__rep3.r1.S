    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # Uses only caller-saved registers.

    movq    %rdi, %rax              # rax = n
    xorl    %r8d, %r8d              # r8 = i

.Lrow_loop:
    movq    %r8, %r10               # r10 = i
    imulq   %rax, %r10              # r10 = i*n
    leaq    (%rsi, %r10, 8), %r11   # r11 = &L[i,0]

    movq    %r8, %r9
    addq    $1, %r9                 # r9 = i+1

    movq    %rdx, %rdi              # rdi = x pointer

    vxorpd  %ymm0, %ymm0, %ymm0

.Lvec_loop:
    cmpq    $4, %r9
    jb      .Lvec_tail

    vmovupd (%r11), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $32, %r11
    addq    $32, %rdi
    subq    $4, %r9
    jmp     .Lvec_loop

.Lvec_tail:
    vxorpd  %xmm4, %xmm4, %xmm4

.Ltail_loop:
    testq   %r9, %r9
    jz      .Ltail_done

    vmovsd  (%r11), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4

    addq    $8, %r11
    addq    $8, %rdi
    subq    $1, %r9
    jmp     .Ltail_loop

.Ltail_done:
    vextractf128 $1, %ymm0, %xmm9
    vaddpd  %xmm9, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm8

    vmovsd  %xmm8, (%rcx, %r8, 8)

    addq    $1, %r8
    cmpq    %rax, %r8
    jb      .Lrow_loop

    vzeroupper
    ret

    .size trmv, .-trmv
