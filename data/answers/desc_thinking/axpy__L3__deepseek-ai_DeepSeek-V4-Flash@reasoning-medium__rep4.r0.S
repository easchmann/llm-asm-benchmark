.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    xor %rcx, %rcx               # i = 0
    mov %rdi, %r8
    sub $3, %r8                  # r8 = n - 3
    jle .Lremainder              # if n <= 3, skip vector loop

    vbroadcastsd %xmm0, %ymm1    # ymm1 = [a, a, a, a]

.Lloop:
    # Process 4 elements at a time
    vmovupd (%rsi,%rcx,8), %ymm2 # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm3 # y[i..i+3]
    vmulpd %ymm1, %ymm2, %ymm2   # a * x[i..i+3]
    vaddpd %ymm2, %ymm3, %ymm3   # y[i..i+3] + a * x[i..i+3]
    vmovupd %ymm3, (%rdx,%rcx,8) # store back
    add $4, %rcx
    cmp %r8, %rcx                # if i <= n-4, continue
    jle .Lloop

    vzeroupper                   # clear AVX state before SSE

.Lremainder:
    cmp %rdi, %rcx               # if i >= n, done
    jge .Ldone

.Lremloop:
    movsd (%rsi,%rcx,8), %xmm2   # load x[i]
    mulsd %xmm0, %xmm2           # a * x[i]
    movsd (%rdx,%rcx,8), %xmm3   # load y[i]
    addsd %xmm2, %xmm3           # y[i] + a*x[i]
    movsd %xmm3, (%rdx,%rcx,8)   # store
    inc %rcx
    cmp %rdi, %rcx
    jl .Lremloop

.Ldone:
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
