    .text
    .globl mvt
    .type mvt, @function
mvt:
    push %rbx
    mov %r9, %r10
    xor %ebx, %ebx
.L1_i:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11d, %r11d
.L1_v:
    lea 4(%r11), %rax
    cmp %rdi, %rax
    ja .L1_h
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    mov %rax, %r11
    jmp .L1_v
.L1_h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.L1_t:
    cmp %rdi, %r11
    jae .L1_d
    vmovsd (%r10,%r11,8), %xmm1
    vmulsd (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r11
    jmp .L1_t
.L1_d:
    vaddsd (%rsi,%rbx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rbx,8)
    lea (%r10,%rdi,8), %r10
    inc %rbx
    cmp %rdi, %rbx
    jb .L1_i

    mov %r9, %r10
    xor %ebx, %ebx
.L2_j:
    vbroadcastsd (%r8,%rbx,8), %ymm2
    xor %r11d, %r11d
.L2_v:
    lea 4(%r11), %rax
    cmp %rdi, %rax
    ja .L2_t
    vmovupd (%r10,%r11,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    mov %rax, %r11
    jmp .L2_v
.L2_t:
    cmp %rdi, %r11
    jae .L2_d
    vmovsd (%r10,%r11,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%r11,8)
    inc %r11
    jmp .L2_t
.L2_d:
    lea (%r10,%rdi,8), %r10
    inc %rbx
    cmp %rdi, %rbx
    jb .L2_j

    vzeroupper
    pop %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
