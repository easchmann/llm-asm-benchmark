    .text
    .globl mvt
    .type mvt, @function
mvt:
    push %rbx
    push %r12
    mov %rdx, %rbx            # x2
    mov %r9, %rdx             # A row pointer for part 1 (r9 stays as original A)
    mov %rdi, %r11
    shl $3, %r11              # row bytes
    mov %rdi, %r12
    and $-4, %r12             # n rounded down to a multiple of 4
    mov %rdi, %r10            # row counter

    # Part 1: x1[i] += dot(A[i,:], y_1)
.Lrow1:
    vxorpd %ymm0, %ymm0, %ymm0
    xor %eax, %eax
    cmp %r12, %rax
    jge .Lvend1
.Lvec1:
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    cmp %r12, %rax
    jl .Lvec1
.Lvend1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmp %rdi, %rax
    jge .Ltend1
.Ltail1:
    vmovsd (%rdx,%rax,8), %xmm1
    vmulsd (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Ltail1
.Ltend1:
    vaddsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add $8, %rsi
    add %r11, %rdx
    dec %r10
    jnz .Lrow1

    # Part 2: x2[j] += A[i,j] * y_2[i]
    mov %rdi, %r10
.Lrow2:
    vbroadcastsd (%r8), %ymm2
    xor %eax, %eax
    cmp %r12, %rax
    jge .Lvend2
.Lvec2:
    vmulpd (%r9,%rax,8), %ymm2, %ymm1
    vaddpd (%rbx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rax,8)
    add $4, %rax
    cmp %r12, %rax
    jl .Lvec2
.Lvend2:
    cmp %rdi, %rax
    jge .Ltend2
.Ltail2:
    vmulsd (%r9,%rax,8), %xmm2, %xmm1
    vaddsd (%rbx,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbx,%rax,8)
    inc %rax
    cmp %rdi, %rax
    jl .Ltail2
.Ltend2:
    add $8, %r8
    add %r11, %r9
    dec %r10
    jnz .Lrow2

    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
