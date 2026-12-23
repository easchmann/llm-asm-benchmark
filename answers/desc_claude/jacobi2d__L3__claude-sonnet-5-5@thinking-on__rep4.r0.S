    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    lea (,%rsi,8), %r8          # row stride in bytes
    mov %r8, %rsi
    neg %rsi                    # -stride
    lea -2(,%r8,1), %r13        # placeholder, overwritten below
    mov %r8, %r13
    shr $3, %r13
    sub $2, %r13                # m = n-2
    vbroadcastsd .Lc02(%rip), %ymm15
.Lstep:
    mov %rdx, %r9
    mov %rcx, %r10
    mov $2, %r15d
.Lpass:
    lea 8(%r9,%r8), %r11        # src (1,1)
    lea 8(%r10,%r8), %r12       # dst (1,1)
    mov %r13, %r14              # rows left
.Lrow:
    mov %r13, %rbx
    cmp $4, %rbx
    jl .Ltail
.Lvloop:
    vmovupd (%r11), %ymm0
    vaddpd -8(%r11), %ymm0, %ymm0
    vaddpd 8(%r11), %ymm0, %ymm0
    vaddpd (%r11,%r8), %ymm0, %ymm0
    vaddpd (%r11,%rsi), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)
    add $32, %r11
    add $32, %r12
    sub $4, %rbx
    cmp $4, %rbx
    jge .Lvloop
.Ltail:
    test %rbx, %rbx
    jz .Lrowdone
.Lsloop:
    vmovsd (%r11), %xmm0
    vaddsd -8(%r11), %xmm0, %xmm0
    vaddsd 8(%r11), %xmm0, %xmm0
    vaddsd (%r11,%r8), %xmm0, %xmm0
    vaddsd (%r11,%rsi), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r12)
    add $8, %r11
    add $8, %r12
    dec %rbx
    jnz .Lsloop
.Lrowdone:
    add $16, %r11
    add $16, %r12
    dec %r14
    jnz .Lrow
    xchg %r9, %r10
    dec %r15d
    jnz .Lpass
    dec %rdi
    jnz .Lstep
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .quad 0x3FC999999999999A
    .section .note.GNU-stack,"",@progbits
