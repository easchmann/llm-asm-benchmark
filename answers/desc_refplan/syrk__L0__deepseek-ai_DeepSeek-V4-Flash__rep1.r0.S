.globl syrk
.text

syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Parameters: n=rdi, m=rsi, C=rdx, A=rcx, alpha=xmm0, beta=xmm1
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movq %rdx, %r14        # r14 = C
    movq %rcx, %r15        # r15 = A

    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # rbx = m - (m % 4) for vector count
    movq %r13, %rbx
    andq $-4, %rbx

    # Outer loop: i from 0..n-1
    xorq %r10, %r10        # i = 0
.Louter:
    cmpq %r12, %r10
    jge .Ldone

    # Inner loop: j from 0..i
    xorq %r11, %r11        # j = 0
.Linner:
    cmpq %r10, %r11
    jg .Lnext_i

    # pointer to row i in A: A + i*m*8
    movq %r15, %rax
    movq %r10, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rcx, %rax        # rax = A + i*m*8

    # pointer to row j in A: A + j*m*8
    movq %r15, %rdx
    movq %r11, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    addq %rcx, %rdx        # rdx = A + j*m*8

    # dot product
    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rbp, %rbp        # k = 0

    cmpq %rbx, %rbp
    jge .Lscalar

.Lvector:
    vmovupd (%rax,%rbp,8), %ymm3
    vmovupd (%rdx,%rbp,8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rbp
    cmpq %rbx, %rbp
    jl .Lvector

    # reduce ymm2 to scalar in xmm5
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovapd %xmm2, %xmm5

.Lscalar:
    cmpq %r13, %rbp
    jge .Lapply

    vmovsd (%rax,%rbp,8), %xmm3
    vmovsd (%rdx,%rbp,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    incq %rbp
    jmp .Lscalar

.Lapply:
    # C[i*n + j] = beta*C[i*n+j] + alpha*d
    movq %r14, %rax
    movq %r10, %rcx
    imulq %r12, %rcx
    addq %r11, %rcx
    shlq $3, %rcx
    addq %rcx, %rax        # rax = &C[i*n + j]

    vmovsd (%rax), %xmm3
    vmulsd %xmm9, %xmm3, %xmm3
    vmovapd %xmm5, %xmm4
    vmulsd %xmm8, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rax)

    incq %r11              # j++
    jmp .Linner

.Lnext_i:
    incq %r10              # i++
    jmp .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
