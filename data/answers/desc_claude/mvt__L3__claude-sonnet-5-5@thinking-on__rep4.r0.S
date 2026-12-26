    .text
    .globl mvt
    .type mvt, @function
mvt:
    push %rbx
    push %r12
    lea -3(%rdi), %rbx          # n-3
    lea (,%rdi,8), %r11         # row stride in bytes
    mov %r9, %r10               # row pointer
    mov %rdi, %r12              # rows remaining

.Lrow1:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %eax, %eax
    cmp %rbx, %rax
    jge .Lt1
.Lv1:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %rbx, %rax
    jl .Lv1
.Lt1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmp %rdi, %rax
    jge .Ld1
.Ls1:
    vmovsd (%r10,%rax,8), %xmm1
    vmulsd (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Ls1
.Ld1:
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    add %r11, %r10
    dec %r12
    jnz .Lrow1

    # part 2
    mov %r9, %r10
    mov %rdi, %r12
.Lrow2:
    vmovsd (%r8), %xmm2
    vbroadcastsd (%r8), %ymm3
    add $8, %r8
    xor %eax, %eax
    cmp %rbx, %rax
    jge .Lt2
.Lv2:
    vmulpd (%r10,%rax,8), %ymm3, %ymm1
    vaddpd (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add $4, %rax
    cmp %rbx, %rax
    jl .Lv2
.Lt2:
    cmp %rdi, %rax
    jge .Ld2
.Ls2:
    vmulsd (%r10,%rax,8), %xmm2, %xmm1
    vaddsd (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rax,8)
    inc %rax
    cmp %rdi, %rax
    jl .Ls2
.Ld2:
    add %r11, %r10
    dec %r12
    jnz .Lrow2

    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
