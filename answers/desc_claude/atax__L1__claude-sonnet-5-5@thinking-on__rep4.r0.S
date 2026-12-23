    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %eax, %eax
.Lzero:
    cmp     %rsi, %rax
    jge     .Lzdone
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero
.Lzdone:
    mov     %rsi, %r11
    and     $-4, %r11              # n rounded down to multiple of 4
    xor     %r10d, %r10d           # i
.Lrow:
    cmp     %rdi, %r10
    jge     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Ldot:
    cmp     %r11, %rax
    jge     .Ldotred
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Ldot
.Ldotred:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldottail:
    cmp     %rsi, %rax
    jge     .Ldotend
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldottail
.Ldotend:
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm1
    xor     %eax, %eax
.Lupd:
    cmp     %r11, %rax
    jge     .Lupdtail
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lupd
.Lupdtail:
    cmp     %rsi, %rax
    jge     .Lnext
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Lupdtail
.Lnext:
    lea     (%rdx,%rsi,8), %rdx
    inc     %r10
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
