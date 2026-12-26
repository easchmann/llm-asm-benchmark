    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}, xmm0 low 64 bits = a

    xor     %rax, %rax             # rax = i = 0
    mov     %rdi, %rcx
    and     $-4, %rcx              # rcx = n rounded down to multiple of 4

.Lvec_loop:
    cmp     %rcx, %rax
    jge     .Lrem_loop

    vmovupd (%rsi,%rax,8), %ymm1   # ymm1 = x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # ymm2 = y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * x[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1    # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx,%rax,8)   # store to y[i..i+3]

    add     $4, %rax
    jmp     .Lvec_loop

.Lrem_loop:
    cmp     %rdi, %rax
    jge     .Ldone

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    inc     %rax
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
