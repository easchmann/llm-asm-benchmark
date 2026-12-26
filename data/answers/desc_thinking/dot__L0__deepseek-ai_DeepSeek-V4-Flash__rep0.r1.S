.text
.globl dot
dot:
    # System V x86-64: 
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # returns xmm0 = dot product

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0
    xorl %eax, %eax              # i = 0

    cmp $4, %rdi
    jl  .Ltail_loop              # if n < 4, scalar only

.Lvec_loop:
    # process 4 doubles if i <= n-4
    leaq -4(%rdi), %rcx
    cmpq %rcx, %rax
    jg  .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm3    # product
    vaddpd  %ymm3, %ymm0, %ymm0    # acc += product
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal reduction of 4 partial sums in ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    # Now sum is in all lanes, use low 64 bits.

.Ltail_loop:
    cmpq %rdi, %rax
    jge .Lfinish
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ltail_loop

.Lfinish:
    vzeroupper
    ret

.size dot, .-dot
