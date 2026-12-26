    .text
    .globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8                # i = 0

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    lea     1(%r8), %r10            # i+1
    mov     %r10, %r11
    and     $-4, %r11               # vector count (multiple of 4)
    vxorpd  %ymm0, %ymm0, %ymm0     # sum = 0

    xor     %r9, %r9                # j = 0

    # Vector part
    test    %r11, %r11
    jz      .Lscalar

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    cmp     %r11, %r9
    jl      .Lvector_loop

    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    cmp     %r10, %r11              # if r11 >= i+1, skip scalar
    jge     .Lstore

.Lscalar_loop:
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    cmp     %r10, %r9
    jl      .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%rcx)
    add     $8, %rcx                # y++

    # Advance to next row: L += n * 8
    mov     %rdi, %rax
    shl     $3, %rax
    add     %rax, %rsi

    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
