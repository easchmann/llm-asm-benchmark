    .text
    .globl gesummv
gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq    %rdi, %rax
    andq    $-4, %rax            # vector trip count

    xorl    %r10d, %r10d         # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorl    %r11d, %r11d
    cmpq    %rax, %r11
    jge     .Lvector_done

.Lvector_loop:
    vmovupd (%r8, %r11, 8), %ymm4
    vmovupd (%rsi, %r11, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx, %r11, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lvector_done:
    # reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpshufd $0xEE, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # reduce ymm3 to scalar
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpshufd $0xEE, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # scalar tail
    cmpq    %rdi, %r11
    jge     .Ltail_done
.Ltail_loop:
    movsd   (%rsi, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%rdx, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm3

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltail_loop
.Ltail_done:

    movsd   %xmm2, (%rcx, %r10, 8)

    # y[i] = alpha * tmp[i] + beta * Bsum
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4          # alpha * Asum
    movsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5          # beta * Bsum
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r9, %r10, 8)

    # advance row pointers by 8*n
    movq    %rdi, %r11
    shlq    $3, %r11
    addq    %r11, %rsi
    addq    %r11, %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
