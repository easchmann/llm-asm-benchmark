    .text
    .globl dot
    .type dot, @function

dot:
    pushq %rbx
    pushq %rbp

    # rdi = n, rsi = x, rdx = y

    # Compute full vector iterations (4 at a time) and remainder
    movq %rdi, %rax
    shrq $2, %rax            # rax = n / 4
    movq %rdi, %rbp
    andq $3, %rbp            # rbp = n % 4

    # Zero accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    testq %rax, %rax
    jz .Lremainder

    # Main vector loop
    xorl %ecx, %ecx          # index counter
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    decq %rax
    jnz .Lvector_loop

    # Horizontal reduction of ymm0: [a,b,c,d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = [c,d]
    vaddpd %xmm1, %xmm0, %xmm0         # xmm0 = [a+c, b+d]
    vmovddup %xmm0, %xmm1              # xmm1 = [a+c, a+c]
    vaddsd %xmm1, %xmm0, %xmm0         # xmm0 = [(a+c)+(b+d), b+d]

.Lremainder:
    testq %rbp, %rbp
    jz .Ldone
    # Advance pointers to the start of remainder
    shlq $3, %rcx                      # rcx = 4*8 = 32 bytes per iteration, times count
    addq %rcx, %rsi
    addq %rcx, %rdx

    xorl %eax, %eax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    decq %rbp
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    popq %rbp
    popq %rbx
    ret

.size dot, .-dot
