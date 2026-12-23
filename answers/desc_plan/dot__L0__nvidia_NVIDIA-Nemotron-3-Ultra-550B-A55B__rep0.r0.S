/* dot.S - AVX2 implementation of double dot(long n, const double *x, const double *y) */

#include <linux/version.h>
#include <asm/asm-offsets.h>

.section .text
.globl dot
.type dot, @function
dot:
    /* 
     * System V AMD64 calling convention:
     *   RDI = n (long)
     *   RSI = x (const double*)
     *   RDX = y (const double*)
     * Return value in XMM0.
     * All XMM/YMM and general-purpose registers used are caller-saved.
     */

    /* Zero the 256-bit accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop counter = n / 4 */
    mov     %rdi, %rcx
    shr     $2, %rcx                # rcx = n >> 2
    test    %rcx, %rcx
    jz      .Lscalar_remainder      # skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles from x
    vmovupd (%rdx), %ymm2           # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1     # x[i] * y[i]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $32, %rsi               # advance x by 4 doubles (32 bytes)
    add     $32, %rdx               # advance y by 4 doubles (32 bytes)
    dec     %rcx
    jnz     .Lvector_loop

    /* Horizontal reduction of YMM0 -> XMM0 */
.Lscalar_remainder:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd    %xmm1, %xmm0, %xmm0   # add high to low
    vshufpd   $1, %xmm0, %xmm0, %xmm1 # swap the two doubles in low 128
    vaddpd    %xmm1, %xmm0, %xmm0   # final sum in xmm0[0]

    /* Process remaining 0-3 elements (n % 4) */
    mov     %rdi, %rcx
    and     $3, %rcx                # rcx = n & 3
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1           # load x[i]
    mulsd   (%rdx), %xmm1           # multiply by y[i]
    addsd   %xmm1, %xmm0            # accumulate
    add     $8, %rsi                # advance pointers by 8 bytes
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                      # avoid AVX-SSE transition penalty
    ret

.size dot, .-dot
