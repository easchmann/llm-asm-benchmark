    .text
    .globl mvt
    .type mvt, @function
mvt:
    # rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    mov     %r9, %r10               # row cursor
    xor     %eax, %eax              # i
1:  # part 1: loop over rows
    vmovsd  (%rsi,%rax,8), %xmm0
    xor     %r11d, %r11d
2:
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    cmp     %rdi, %r11
    jb      2b
    vmovsd  %xmm0, (%rsi,%rax,8)
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jb      1b

    # part 2
    mov     %r9, %r10
    xor     %eax, %eax
3:
    vbroadcastsd (%r8,%rax,8), %ymm0
    xor     %r11d, %r11d
4:  # vector loop
    lea     4(%r11), %rcx
    cmp     %rdi, %rcx
    ja      5f
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    mov     %rcx, %r11
    jmp     4b
5:  # scalar tail
    cmp     %rdi, %r11
    jae     6f
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    inc     %r11
    jmp     5b
6:
    lea     (%r10,%rdi,8), %r10
    inc     %rax
    cmp     %rdi, %rax
    jb      3b
    vzeroupper
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
