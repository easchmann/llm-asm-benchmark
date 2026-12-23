.text
.globl trmv
.type trmv,@function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Lend

    xorq    %r8, %r8          # i = 0

.Louter:
    cmpq    %rdi, %r8
    jge     .Lend

    movq    %r8, %r9
    imulq   %rdi, %r9         # r9 = i*n
    leaq    (%rsi,%r9,8), %r10   # r10 = pointer to row i of L

    leaq    1(%r8), %r11      # r11 = count = i+1

    movq    %r11, %r12
    andq    $-4, %r12         # r12 = count rounded down to multiple of 4

    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rax, %rax        # j = 0

.Lvec:
    cmpq    %r12, %rax
    jge     .Lvecdone
    vmovupd (%r10,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Lvec

.Lvecdone:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Lscalar:
    cmpq    %r11, %rax
    jge     .Lstore
    movsd   (%r10,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size trmv, .-trmv
