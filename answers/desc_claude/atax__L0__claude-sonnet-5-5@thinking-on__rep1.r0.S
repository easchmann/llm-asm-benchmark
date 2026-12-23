    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
.Lzero:
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jne     .Lzero

    mov     %rsi, %r11
    and     $-4, %r11
    xor     %r10d, %r10d
.Louter:
    cmp     %rdi, %r10
    jge     .Ldone
    xorpd   %xmm1, %xmm1
    xor     %eax, %eax
.Ldot:
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %rax
    cmp     %rsi, %rax
    jne     .Ldot
    movsd   %xmm1, (%r9,%r10,8)

    vbroadcastsd %xmm1, %ymm3
    xor     %eax, %eax
.Lv4:
    cmp     %r11, %rax
    jge     .Ltail
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lv4
.Ltail:
    cmp     %rsi, %rax
    jge     .Lnext
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r8,%rax,8), %xmm2
    movsd   %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Ltail
.Lnext:
    lea     (%rdx,%rsi,8), %rdx
    inc     %r10
    jmp     .Louter
.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
