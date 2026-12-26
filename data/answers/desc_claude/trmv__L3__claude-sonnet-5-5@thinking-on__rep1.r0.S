.text
.globl trmv
.type trmv, @function
trmv:
    test    %rdi, %rdi
    jle     .Ldone
    mov     %rsi, %r8            # row pointer
    lea     (,%rdi,8), %r9       # row stride in bytes
    xor     %r10, %r10           # i = 0
.Lrow:
    lea     1(%r10), %r11        # count = i+1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm2, %xmm2, %xmm2
    xor     %rax, %rax           # j = 0
    mov     %r11, %rsi
    and     $-4, %rsi            # vector limit
.Lvec:
    cmp     %rsi, %rax
    jge     .Ltail
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Lvec
.Ltail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ltl:
    cmp     %r11, %rax
    jge     .Lstore
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ltl
.Lstore:
    vmovsd  %xmm0, (%rcx,%r10,8)
    add     %r9, %r8
    inc     %r10
    cmp     %rdi, %r10
    jl      .Lrow
    vzeroupper
.Ldone:
    ret
.size trmv, .-trmv
.section .note.GNU-stack,"",@progbits
