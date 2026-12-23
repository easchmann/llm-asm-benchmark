    .text
    .globl bicg
    .type bicg, @function
bicg:
    mov     8(%rsp), %r10          # r
    push    %rbx
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
.Lz:
    cmp     %rdi, %rax
    jge     .Lzd
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lz
.Lzd:
    xor     %r11, %r11             # i
    mov     %rdi, %rbx
    and     $-4, %rbx              # vector limit
.Lrow:
    cmp     %rsi, %r11
    jge     .Ldone
    vbroadcastsd (%r10,%r11,8), %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %rax, %rax
.Lvec:
    cmp     %rbx, %rax
    jge     .Lred
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $4, %rax
    jmp     .Lvec
.Lred:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm3
.Ltail:
    cmp     %rdi, %rax
    jge     .Lend
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    inc     %rax
    jmp     .Ltail
.Lend:
    vmovsd  %xmm3, (%r8,%r11,8)
    lea     (%rdx,%rdi,8), %rdx
    inc     %r11
    jmp     .Lrow
.Ldone:
    vzeroupper
    pop     %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
