/*
 * scal - Scale vector x by scalar a: x = a * x
 * 
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI calling convention:
 *   n   -> %rdi
 *   a   -> %xmm0
 *   x   -> %rsi
 */
#include <sys/cdefs.h>

	.section .text
	.balign 32
	.type scal, @function
	.globl scal

scal:
	/* Broadcast scalar a to all lanes of YMM0 (4 doubles) */
	vbroadcastsd %xmm0, %ymm0

	/* Test if n >= 4 to use vectorized loop */
	cmp $4, %rdi
	jl .Lscalar

	/* Vectorized loop: process 4 doubles per iteration */
.Lvector_loop:
	/* Load 4 doubles from x */
	vmovupd (%rsi), %ymm1
	/* Multiply by scalar a */
	vmulpd %ymm0, %ymm1, %ymm1
	/* Store back to x */
	vmovupd %ymm1, (%rsi)

	/* Advance pointer by 4 elements (32 bytes) */
	add $32, %rsi
	/* Decrement n by 4 */
	sub $4, %rdi
	/* Continue while n >= 4 */
	cmp $4, %rdi
	jge .Lvector_loop

	/* Handle remaining elements (0-3) */
	test %rdi, %rdi
	je .Lreturn

.Lscalar:
	/* Scalar cleanup loop for remaining 1-3 elements */
.Lscalar_loop:
	vmovsd (%rsi), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%rsi)
	add $8, %rsi
	dec %rdi
	jnz .Lscalar_loop

.Lreturn:
	vzeroupper
	ret

	.size scal, .-scal
