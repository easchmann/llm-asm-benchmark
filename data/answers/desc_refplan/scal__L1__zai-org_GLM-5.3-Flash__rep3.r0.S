# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i in [0, n)

    .text
    .globl  scal
    .type   scal, @function

# System V AMD64:
#   n  -> rdi
#   a  -> xmm0
#   x  -> rsi
# Uses only caller-saved registers (rax, rcx, rdx, xmm0/ymm0, xmm1/ymm1).

scal:
    # rax = n & -4  (count covered by the vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = { a, a, a, a } broadcast; xmm0 low lane still holds a
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i
    xorl    %ecx, %ecx

.Lvector_loop:
    cmpq    %rax, %rcx              # i < (n & -4) ?
    jae     .Lscalar_start
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (8-byte aligned ok)
    vmulpd  %ymm0, %ymm1, %ymm1     # multiply by a in all four lanes
    vmovupd %ymm1, (%rsi,%rcx,8)    # store back
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_start:
.Lscalar_loop:
    cmpq    %rdi, %rcx              # i < n ?
    jae     .Ldone
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1   # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
