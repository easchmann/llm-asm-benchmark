    .text
    .globl trmv
    .type trmv, @function

trmv:
    # System V: rdi=n, rsi=L, rdx=x, rcx=y
    xorl    %r8d, %r8d          # i = 0

.Lrow_loop:
    cmpq    %r8, %rdi
    jge     .Lend

    # r10 = i+1, r11 = (i+1) & -4
    leaq    1(%r8), %r10
    movq    %r10, %r11
    andq    $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0

    # vector loop for j=0..r11-1 step 4
    xorl    %r9d, %r9d
    testq   %r11, %r11
    jz      .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      .Lvector_loop

    # Correct reduction for 256-bit ymm0:
    # add upper 128 to lower 128
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # now xmm0 has 2 doubles, reduce with 128-bit vhaddpd
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # now xmm0[0] is the sum
    vmovq   %xmm0, %rax

.Lscalar_start:
    movq    %r11, %r9
    cmpq    %r10, %r9
    jge     .Lstore

.Lscalar_loop:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = sum

    leaq    (%rsi,%rdi,8), %rsi
    incq    %r8
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    ret
    .size trmv, .-trmv
