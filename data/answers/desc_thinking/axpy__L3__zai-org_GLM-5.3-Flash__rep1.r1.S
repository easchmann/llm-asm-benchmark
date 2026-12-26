# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i], for i in [0, n)
#
# System V AMD64 ABI:
#   rdi   = n
#   xmm0  = a (double, low 64 bits)
#   rsi   = x
#   rdx   = y
#
# Strategy: process 4 doubles at a time with AVX (256-bit), then a
# scalar tail loop for the remainder (n & 3).

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast the scalar a into all four lanes of ymm0.
    # (VBROADCASTSD with a register source requires AVX-512, so spill the
    # scalar into the red zone of this leaf function and broadcast from
    # memory, which is legal under AVX2.)
    movq        %xmm0, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm0

    # rcx = number of full 4-double blocks (n / 4)
    movq        %rdi, %rcx
    shrq        $2, %rcx
    jrcxz       .Ltail              # fewer than 4 elements -> tail only

.Lvec:
    vmovupd     (%rsi), %ymm1       # load 4 doubles of x (unaligned)
    vmulpd      %ymm0, %ymm1, %ymm1 # a * x
    vaddpd      (%rdx), %ymm1, %ymm1# + y (unaligned)
    vmovupd     %ymm1, (%rdx)       # store back to y
    addq        $32, %rsi
    addq        $32, %rdx
    subq        $1, %rcx
    jne         .Lvec

.Ltail:
    # rax = n & 3 : remaining elements handled one at a time
    movq        %rdi, %rax
    andq        $3, %rax
    je          .Ldone

.Ltail_loop:
    vmovsd      (%rsi), %xmm1       # load double from x
    vmulsd      %xmm0, %xmm1, %xmm1 # a * x
    vaddsd      (%rdx), %xmm1, %xmm1# + y
    vmovsd      %xmm1, (%rdx)       # store back to y
    addq        $8, %rsi
    addq        $8, %rdx
    subq        $1, %rax
    jne         .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
