#include <sys/asm.h>

/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * rdi = n
 * rsi = x
 * rdx = y
 * xmm0 = a
 */
.section .text
.balign 16
.globl axpy
.type axpy,@function
axpy:
    /* Broadcast scalar a to all four lanes of ymm0.
     * xmm0 (low 64 bits) still holds a for the scalar tail. */
    vbroadcastsd    %xmm0, %ymm0

    /* rax = n rounded down to a multiple of 4 (n & -4) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* rcx = element index i, start at 0 */
    xor     %rcx, %rcx

    /* ---- Vector loop: process 4 doubles per iteration ---- */
    cmp     %rax, %rcx
    jge     .Lscalar_loop

.Lvector_loop:
    /* ymm1 = x[i..i+3] */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* ymm1 = a * x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* ymm1 += y[i..i+3] */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    /* y[i..i+3] = ymm1 */
    vmovupd %ymm1, (%rdx,%rcx,8)

    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    /* ---- Scalar loop: handle remaining 0..3 elements ---- */
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone

    /* xmm1 = x[i] */
    vmovsd  (%rsi,%rcx,8), %xmm1
    /* xmm1 = a * x[i] */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* xmm1 += y[i] */
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
    /* y[i] = xmm1 */
    vmovsd  %xmm1, (%rdx,%rcx,8)

    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    /* Clean upper YMM state for legacy SSE callers */
    vzeroupper
    ret

.size axpy, .-axpy
