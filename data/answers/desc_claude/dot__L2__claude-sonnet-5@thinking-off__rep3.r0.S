/* call-id: 458071 */
#include <stdint.h>

/*
 * double dot(long n, const double *x, const double *y)
 *
 * rdi = n, rsi = x, rdx = y
 * returns xmm0 = dot product
 */

.text
.globl dot
.type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0      /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* accumulator 1 */

    xor     %rcx, %rcx               /* index i = 0 */

    mov     %rdi, %rax
    cmp     $8, %rax
    jl      .Ltail_setup

    /* n >= 8: process 8 doubles per iteration (2x4) */
    mov     %rax, %r8
    and     $-8, %r8                 /* r8 = largest multiple of 8 <= n */

.Lmain_loop:
    cmp     %r8, %rcx
    jge     .Ltail_setup

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0

    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1

    add     $8, %rcx
    jmp     .Lmain_loop

.Ltail_setup:
    /* combine ymm0 and ymm1 */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* process remaining in groups of 4 using AVX */
.Lvec4_loop:
    mov     %rdi, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .Lvec4_done

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0

    add     $4, %rcx
    jmp     .Lvec4_loop

.Lvec4_done:
    /* horizontal reduce ymm0 -> xmm0 scalar sum */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* scalar tail loop for remaining elements */
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%rdx,%rcx,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0

    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
