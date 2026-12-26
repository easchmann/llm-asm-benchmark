# void scal(long n, double a, double *x)
# System V calling convention:
#   rdi  = n        (1st integer arg)
#   xmm0 = a        (1st floating-point arg)
#   rsi  = x        (2nd integer arg: the pointer; note it is rsi, not rdx,
#                    because the 2nd argument slot is taken by the double a)
# Multiplies every element of x by a, in place.

    .text
    .globl scal
scal:
    # Broadcast scalar a across ymm1 (low 128 bits also hold a)
    vbroadcastsd %xmm0, %ymm1

    # Main loop: process 4 doubles per iteration with AVX
.Lvec_loop:
    cmp  $4, %rdi
    jl   .Ltail
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lvec_loop

    # Tail: process remaining elements one at a time with scalar SSE
.Ltail:
    test    %rdi, %rdi
    je      .Ldone
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi)
    add     $8, %rsi
    sub     $1, %rdi
    jmp     .Ltail

.Ldone:
    ret
