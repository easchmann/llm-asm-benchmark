# void scal(long n, double a, double *x)
# Multiplies each element of x (n doubles) by a, in place.
# System V AMD64: n = rdi, a = xmm0, x = rsi

    .text
    .globl  scal
    .type   scal, @function
scal:
    # rcx = n
    mov     %rdi, %rcx
    # rax = pointer to x
    mov     %rsi, %rax

    # Broadcast scalar multiplier to all lanes of a YMM register
    vbroadcastsd %xmm0, %ymm0

    # Main loop: process 8 doubles (2 x 4-lane YMM) per iteration
    mov     %rcx, %rdx
    shr     $3, %rdx            # number of 8-element blocks
    test    %rdx, %rdx
    je      .Lrem8

.Lloop8:
    vmovupd (%rax), %ymm1
    vmovupd 32(%rax), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm1, (%rax)
    vmovupd %ymm2, 32(%rax)
    add     $64, %rax
    dec     %rdx
    jne     .Lloop8

.Lrem8:
    # remainder after the 8-element blocks
    and     $7, %rcx
    test    %rcx, %rcx
    je      .Ldone

.Lremloop:
    vmulsd  (%rax), %xmm0, %xmm1
    vmovsd  %xmm1, (%rax)
    add     $8, %rax
    dec     %rcx
    jne     .Lremloop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
