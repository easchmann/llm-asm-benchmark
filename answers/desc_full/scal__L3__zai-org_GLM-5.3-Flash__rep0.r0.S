# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rdx = x
# Multiplies every element of x by a, in place.

    .text
    .globl scal
scal:
    # Broadcast scalar a across ymm1 (low 64 bits of ymm1 also hold a)
    vbroadcastsd %xmm0, %ymm1

    # Main loop: process 4 doubles per iteration with AVX
.Lvec_loop:
    cmp  $4, %rdi
    jl   .Ltail
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lvec_loop

    # Tail: process remaining elements one at a time with scalar SSE
.Ltail:
    test    %rdi, %rdi
    je      .Ldone
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    add     $8, %rdx
    sub     $1, %rdi
    jmp     .Ltail

.Ldone:
    ret
