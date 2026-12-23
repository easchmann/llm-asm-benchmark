.text
.globl trmv

trmv:
    # Inputs: rdi=n, rsi=L, rdx=x, rcx=y
    # Save n in r12 (callee-saved, so push/pop)
    pushq   %r12
    movq    %rdi, %r12       # r12 = n
    testq   %r12, %r12
    je      .Lend

    xorl    %r8d, %r8d       # i = 0

.Lrow_loop:
    # r8 = i, rsi = &L[i*n], rdx = x, rcx = y, r12 = n
    leaq    1(%r8), %r10     # r10 = i + 1
    movq    %r10, %r11
    andq    $-4, %r11        # r11 = (i+1) & ~3

    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %r9d, %r9d       # j = 0

    cmpq    %r11, %r9
    jge     .Lvec_done

.Lvec_loop:
    vmovupd 0(%rsi, %r9, 8), %ymm1
    vmulupd 0(%rdx, %r9, 8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm0, %xmm1, %xmm0
    movhlps   %xmm0, %xmm1
    vaddsd    %xmm0, %xmm1, %xmm0

    cmpq    %r10, %r9
    jge     .Lstore

.Lscalar_loop:
    vmovsd  0(%rsi, %r9, 8), %xmm1
    vmulsd  0(%rdx, %r9, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, 0(%rcx, %r8, 8)

    # Advance rsi by 8*n
    leaq    (%rsi, %r12, 8), %rsi

    incq    %r8
    cmpq    %r12, %r8
    jl      .Lrow_loop

.Lend:
    vzeroupper
    popq    %r12
    ret
