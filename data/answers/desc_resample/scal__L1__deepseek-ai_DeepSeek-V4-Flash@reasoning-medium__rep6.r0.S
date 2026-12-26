// scal.S - x86-64 assembly implementation of void scal(long n, double a, double *x)
// Uses AVX2 for 4‑element vectorization, falls back to scalar for the remainder.

    .text
    .globl scal
    .type scal, @function

scal:
    // System V calling convention:
    //   rdi = n (long)
    //   xmm0 = a (double)
    //   rdx = x (double*)

    // Broadcast scalar a into all four lanes of YMM0.
    vbroadcastsd %xmm0, %ymm0       // ymm0 = [a, a, a, a]

    // Vector loop: process 4 doubles per iteration.
    cmpq $4, %rdi
    jl .Lscalar

.Lvector:
    vmovupd (%rdx), %ymm1          // load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1     // scale by a
    vmovupd %ymm1, (%rdx)          // store back
    addq $32, %rdx                  // advance pointer by 4*8 = 32 bytes
    subq $4, %rdi                   // n -= 4
    cmpq $4, %rdi
    jge .Lvector

.Lscalar:
    // Handle the remaining n (0,1,2,3) with scalar doubles.
    testq %rdi, %rdi
    jle .Ldone

.Lscalar_loop:
    movsd (%rdx), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rdx                   // advance by one double
    decq %rdi
    jg .Lscalar_loop

.Ldone:
    vzeroupper                       // clean up AVX state (preserves xmm0)
    ret

    .size scal, .-scal
