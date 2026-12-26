/* axpy.s - AVX2 optimized implementation of axpy (y = a*x + y) */
#include <sys/asm.h>

.text
.align 32
.type axpy, @function
.globl axpy

axpy:
    /* Arguments (System V AMD64 ABI):
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     */
    
    testq %rdi, %rdi
    jle .L_return

    /* Broadcast scalar 'a' to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Align y to 32-byte boundary if needed */
    movq %rdx, %rax
    andq $31, %rax
    je .L_aligned_start

    /* Misaligned: process scalar elements until y is aligned */
    subq %rax, %rdi       /* Adjust remaining count */
    jle .L_scalar_cleanup

.L_align_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .L_align_loop

.L_aligned_start:
    /* Main vector loop: process 4 doubles per iteration (256-bit) */
    cmpq $4, %rdi
    jl .L_scalar_cleanup

    /* Use r8 as counter for vector iterations */
    movq %rdi, %r8
    shrq $2, %r8          /* r8 = n / 4 */
    jz .L_scalar_cleanup

.L_vector_loop:
    vmovupd (%rsi), %ymm1         /* Load 4 x elements (unaligned) */
    vfmadd231pd %ymm0, (%rdx), %ymm1  /* ymm1 = a*x + y */
    vmovupd %ymm1, (%rdx)         /* Store 4 y elements (unaligned) */
    addq $32, %rsi
    addq $32, %rdx
    decq %r8
    jnz .L_vector_loop

    /* Process remaining elements (n % 4) */
    andq $3, %rdi
    jz .L_return

.L_scalar_cleanup:
    /* Scalar epilogue for 1-3 remaining elements */
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    decq %rdi
    jz .L_return
    addq $8, %rsi
    addq $8, %rdx

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    decq %rdi
    jz .L_return
    addq $8, %rsi
    addq $8, %rdx

    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

.L_return:
    vzeroupper
    ret

.size axpy, .-axpy
