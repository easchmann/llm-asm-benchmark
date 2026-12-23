.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    xorq    %rax, %rax
    movq    %rdi, %rcx
    andq    $-4, %rcx          # rcx = largest multiple of 4 <= n
    vbroadcastsd %xmm0, %ymm1  # ymm1 = {a,a,a,a}

.Lvec_loop:
    cmpq    %rcx, %rax
    jge     .Lvec_done
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    cmpq    %rdi, %rax
    jge     .Ldone

.Lscalar_loop:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
