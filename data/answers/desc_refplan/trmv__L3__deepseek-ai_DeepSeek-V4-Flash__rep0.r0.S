    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8              # i = 0
.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # r10 = i + 1
    mov     %r8, %r10
    inc     %r10                  # r10 = i+1

    # r11 = (i+1) & -4  (multiple of 4 <= i+1)
    mov     %r10, %r11
    and     $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # Vector part: j = 0 .. r11-1 step 4
    xor     %r9, %r9              # j = 0
    test    %r11, %r11
    jz      .Lscalar_start

.Lvector_loop:
    vmovupd (%rsi,%r9,8), %ymm1   # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    cmp     %r11, %r9
    jl      .Lvector_loop

.Lscalar_start:
    # Reduce ymm0 to a scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # xmm0[0] = sum of four lanes

    # Now scalar part: j from r11 to i (inclusive)
    mov     %r11, %r9
.Lscalar_loop:
    cmp     %r8, %r9
    jg      .Lstore
    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    jmp     .Lscalar_loop

.Lstore:
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = sum

    # Advance pointer to next row: L += 8*n
    lea     (%rsi,%rdi,8), %rsi

    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
