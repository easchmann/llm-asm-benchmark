.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Preserve a in xmm3 for scalar remainder
    movsd %xmm0, %xmm3

    # rcx = n / 4
    mov %rdi, %rcx
    shr $2, %rcx
    je .Lscalar_loop

    # Broadcast a to 4 lanes: ymm0 = [a, a, a, a]
    vbroadcastsd %xmm3, %ymm0
    xor %eax, %eax               # i = 0

.Lvector_loop:
    # Load 4 doubles
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    # ymm1 = a * x
    vmulpd %ymm1, %ymm0, %ymm1
    # ymm2 = a * x + y
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)   # store back
    add $4, %rax
    dec %rcx
    jne .Lvector_loop

.Lscalar_loop:
    # Compute remaining elements = n - 4*(n/4)
    mov %rdi, %rcx
    sub %rax, %rcx
    je .Ldone

.Lscalar_loop_start:
    movsd (%rsi,%rax,8), %xmm1   # load x[i]
    movsd (%rdx,%rax,8), %xmm2   # load y[i]
    movapd %xmm3, %xmm0          # a
    mulsd %xmm1, %xmm0           # a * x[i]
    addsd %xmm2, %xmm0           # a*x[i] + y[i]
    movsd %xmm0, (%rdx,%rax,8)   # store y[i]
    inc %rax
    dec %rcx
    jne .Lscalar_loop_start

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
