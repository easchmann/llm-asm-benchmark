.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    movsd %xmm0, %xmm3           # save a in xmm3
    xor %eax, %eax               # i = 0
    mov %rdi, %rcx
    shr $2, %rcx                 # rcx = n / 4
    je .Lscalar_loop

    vbroadcastsd %xmm3, %ymm0    # ymm0 = [a, a, a, a]

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vmulpd %ymm1, %ymm0, %ymm1     # a * x[i..i+3]
    vaddpd %ymm1, %ymm2, %ymm2     # a*x + y
    vmovupd %ymm2, (%rdx,%rax,8)
    add $4, %rax
    dec %rcx
    jne .Lvector_loop

.Lscalar_loop:
    mov %rdi, %rcx
    sub %rax, %rcx               # remaining = n - i
    je .Ldone

.Lscalar_loop_start:
    movsd (%rsi,%rax,8), %xmm1   # x[i]
    movsd (%rdx,%rax,8), %xmm2   # y[i]
    movapd %xmm3, %xmm0          # a
    mulsd %xmm1, %xmm0           # a * x[i]
    addsd %xmm2, %xmm0           # a*x[i] + y[i]
    movsd %xmm0, (%rdx,%rax,8)
    inc %rax
    dec %rcx
    jne .Lscalar_loop_start

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
