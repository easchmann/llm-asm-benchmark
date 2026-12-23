    .text
    .globl mvt
    .type mvt, @function
mvt:
    lea     (,%rdi,8), %r11          # row stride in bytes
    xor     %r10d, %r10d
.Lp1_i:
    vmovsd  (%rsi,%r10,8), %xmm0
    xor     %eax, %eax
.Lp1_j:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp1_j
    vmovsd  %xmm0, (%rsi,%r10,8)
    add     %r11, %r9
    inc     %r10
    cmp     %rdi, %r10
    jl      .Lp1_i
    # restore A base
    mov     %r11, %rax
    imul    %rdi, %rax
    sub     %rax, %r9

    xor     %r10d, %r10d
.Lp2_vec:
    lea     4(%r10), %rax
    cmp     %rdi, %rax
    jg      .Lp2_tail
    vmovupd (%rdx,%r10,8), %ymm0
    lea     (%r9,%r10,8), %rsi
    xor     %eax, %eax
.Lp2_vj:
    vbroadcastsd (%r8,%rax,8), %ymm1
    vmulpd  (%rsi), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     %r11, %rsi
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp2_vj
    vmovupd %ymm0, (%rdx,%r10,8)
    add     $4, %r10
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %rdi, %r10
    jge     .Ldone
    vmovsd  (%rdx,%r10,8), %xmm0
    lea     (%r9,%r10,8), %rsi
    xor     %eax, %eax
.Lp2_tj:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r11, %rsi
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lp2_tj
    vmovsd  %xmm0, (%rdx,%r10,8)
    inc     %r10
    jmp     .Lp2_tail
.Ldone:
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
