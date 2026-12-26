# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Uses AVX for the main vectorized loop (4 doubles per iteration),
# SSE2-style scalar loop for the remainder (n & 3 elements).

    .text
    .globl scal
    .type scal, @function

scal:
    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # rax = number of elements processed in vector chunks (n & ~3)
    movq    %rdi, %rax
    andq    $~3, %rax

    # rcx = pointer to first element handled by the tail loop
    leaq    (%rsi,%rax,8), %rcx
    # r8  = one-past-the-end pointer of the whole array
    leaq    (%rsi,%rdi,8), %r8

    # ---- main AVX loop: 4 doubles per iteration ----
    xorl    %edx, %edx
.Lvec_loop:
    cmpq    %rax, %rdx
    jae     .Ltail
    vmulpd  (%rsi,%rdx,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rdx,8)
    addq    $4, %rdx
    jmp     .Lvec_loop

    # ---- tail loop: 1 double at a time (up to 3 elements) ----
.Ltail:
    cmpq    %r8, %rcx
    jae     .Ldone
.Ltail_loop:
    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    cmpq    %r8, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
