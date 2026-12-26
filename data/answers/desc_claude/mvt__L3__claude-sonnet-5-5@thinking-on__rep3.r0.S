    .text
    .globl mvt
    .type mvt, @function
mvt:
    push %rbx
    push %r12
    mov %rdi, %r12
    and $-4, %r12            # vector limit
    mov %r9, %r11            # row pointer
    mov %rdi, %rbx           # row counter

.Lrow1:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %eax, %eax
.Lv1:
    cmp %r12, %rax
    jge .Lh1
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    jmp .Lv1
.Lh1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lt1:
    cmp %rdi, %rax
    jge .Ls1
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .Lt1
.Ls1:
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    lea (%r11,%rdi,8), %r11
    dec %rbx
    jnz .Lrow1

    mov %r9, %r11
    mov %rdi, %rbx
.Lrow2:
    vbroadcastsd (%r8), %ymm2
    add $8, %r8
    xor %eax, %eax
.Lv2:
    cmp %r12, %rax
    jge .Lt2
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add $4, %rax
    jmp .Lv2
.Lt2:
    cmp %rdi, %rax
    jge .Ln2
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rax,8)
    inc %rax
    jmp .Lt2
.Ln2:
    lea (%r11,%rdi,8), %r11
    dec %rbx
    jnz .Lrow2

    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
