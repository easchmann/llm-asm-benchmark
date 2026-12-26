# void scal(long n, double a, double *x)
# n = rdi, a = xmm0, x = rsi

.globl scal
.type scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    andq    $-4, %rcx        # number of elements processable in groups of 4
    xorq    %rax, %rax

    cmpq    $4, %rdi
    jl      .Ltail_setup

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvec_loop

.Ltail_setup:
    vzeroupper
    movq    %rax, %rcx
    jmp     .Lscalar_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
