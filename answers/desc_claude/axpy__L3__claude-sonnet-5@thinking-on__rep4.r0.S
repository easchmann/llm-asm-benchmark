.text
.globl axpy
.type axpy,@function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}

    xor %rcx, %rcx                 # rcx = index
    mov %rdi, %rax
    and $-4, %rax                  # rax = n rounded down to multiple of 4

    cmp %rax, %rcx
    jge .Lrem

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm2   # load x[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm2    # ymm2 = a * x
    vmovupd (%rdx,%rcx,8), %ymm3   # load y[i..i+3]
    vaddpd  %ymm3, %ymm2, %ymm2    # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx,%rcx,8)   # store y[i..i+3]
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lloop4

.Lrem:
    cmp %rdi, %rcx
    jge .Ldone

.Lloop1:
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rdx,%rcx,8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lloop1

.Ldone:
    vzeroupper
    ret
.size axpy,.-axpy
