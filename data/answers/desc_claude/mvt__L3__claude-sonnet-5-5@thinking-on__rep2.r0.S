    .text
    .globl mvt
    .type mvt, @function
mvt:
    test    %rdi, %rdi
    jle     .Lret
    mov     %r9, %r10              # r10 = row pointer (A)
    mov     %rdi, %r9
    and     $-4, %r9               # r9 = n & ~3 (vector limit)
    xor     %eax, %eax             # i = 0

# ---- Part 1: x1[i] += dot(A[i,:], y_1) ----
.Lp1_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r11d, %r11d
    cmp     %r9, %r11
    jge     .Lp1_vend
.Lp1_vloop:
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r11
    cmp     %r9, %r11
    jl      .Lp1_vloop
.Lp1_vend:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmp     %rdi, %r11
    jge     .Lp1_tend
.Lp1_tloop:
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    cmp     %rdi, %r11
    jl      .Lp1_tloop
.Lp1_tend:
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp1_row

# ---- Part 2: x2[j] += A[i,j] * y_2[i] ----
    # recompute A pointer: r10 is now A + n*n*8; subtract
    mov     %rdi, %r11
    imul    %rdi, %r11
    shl     $3, %r11
    sub     %r11, %r10
    xor     %eax, %eax

.Lp2_row:
    vbroadcastsd (%r8,%rax,8), %ymm0
    xor     %r11d, %r11d
    cmp     %r9, %r11
    jge     .Lp2_vend
.Lp2_vloop:
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    add     $4, %r11
    cmp     %r9, %r11
    jl      .Lp2_vloop
.Lp2_vend:
    cmp     %rdi, %r11
    jge     .Lp2_tend
.Lp2_tloop:
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    inc     %r11
    cmp     %rdi, %r11
    jl      .Lp2_tloop
.Lp2_tend:
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp2_row

    vzeroupper
.Lret:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
