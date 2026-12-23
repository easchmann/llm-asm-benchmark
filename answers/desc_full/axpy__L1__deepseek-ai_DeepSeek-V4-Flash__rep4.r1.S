    .text
    .globl axpy
    .type axpy, @function
axpy:
    // rdi = n, xmm0 = a, rsi = x, rdx = y

    xor %eax, %eax          // i = 0

    // vector loop: 4 at a time
    mov %rdi, %r8
    shr $2, %r8             // r8 = n / 4

.Lvec:
    test %r8, %r8
    jz  .Lscalar_start

    vbroadcastsd %xmm0, %ymm1
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)

    add $4, %rax
    dec %r8
    jmp .Lvec

.Lscalar_start:
    // tail: rdi = n, rax = current index
    sub %rax, %rdi          // remaining = n - i

.Lscalar:
    test %rdi, %rdi
    jle .Ldone

    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)

    inc %rax
    dec %rdi
    jmp .Lscalar

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
