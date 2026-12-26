    .text
    .globl mvt
    .type mvt, @function
mvt:
    test    %rdi, %rdi
    jle     9f
    # ---- part 1: x1[i] += dot(A[i,:], y_1) ----
    xor     %r10d, %r10d
    mov     %r9, %r11
10:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
2:
    add     $4, %rax
    cmp     %rdi, %rax
    jg      3f
    vmovupd -32(%r11,%rax,8), %ymm1
    vmulpd  -32(%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    jmp     2b
3:
    sub     $4, %rax
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
4:
    cmp     %rdi, %rax
    jge     5f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     4b
5:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    lea     (%r11,%rdi,8), %r11
    inc     %r10
    cmp     %rdi, %r10
    jl      10b

    # ---- part 2: x2[i] += sum_j A[j][i]*y_2[j] ----
    xor     %r10d, %r10d
    mov     %r9, %r11
20:
    vbroadcastsd (%r8,%r10,8), %ymm2
    xor     %eax, %eax
22:
    add     $4, %rax
    cmp     %rdi, %rax
    jg      23f
    vmovupd -32(%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  -32(%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, -32(%rdx,%rax,8)
    jmp     22b
23:
    sub     $4, %rax
24:
    cmp     %rdi, %rax
    jge     25f
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    inc     %rax
    jmp     24b
25:
    lea     (%r11,%rdi,8), %r11
    inc     %r10
    cmp     %rdi, %r10
    jl      20b
    vzeroupper
9:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
