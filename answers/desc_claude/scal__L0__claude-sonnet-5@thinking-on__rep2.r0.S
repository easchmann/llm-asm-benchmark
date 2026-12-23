.text
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# n -> rdi, a -> xmm0, x -> rsi

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}

    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    xorq    %rcx, %rcx

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lrem_start

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lrem_start:
    vzeroupper

.Lrem_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lrem_loop

.Ldone:
    ret

.size scal, .-scal
