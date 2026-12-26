/* scal(long n, double a, double *x)
 *
 * System V AMD64 inputs:  rdi = n,  xmm0 = a,  rdx = x
 * x is updated in place:  x[i] = a * x[i]
 *
 * Strategy:
 *   - broadcast 'a' once into a ymm register
 *   - a short scalar prologue brings the pointer to a 32-byte boundary
 *   - a 4-wide AVX loop (8 doubles per iteration) handles the bulk
 *   - 2-wide and 1-wide tails cover the remaining elements
 *   - vzeroupper on exit to avoid AVX<->SSE transition penalties for the caller
 */

	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align	4

scal:
	testq	%rdi, %rdi		/* n <= 0 -> nothing to do (n >= 1 in spec) */
	jle	.Lret

	vbroadcastsd	%xmm0, %ymm1	/* ymm1 = [a, a, a, a] */

	movq	%rdx, %rsi		/* rsi = running pointer into x        */
	movq	%rdi, %rcx		/* rcx = remaining element count       */

	/* --- scalar prologue: align the pointer to 32 bytes (<= 3 iterations) --- */
.Lalign:
	testl	$31, %esi
	jz	.Laligned
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jz	.Lexit
	jmp	.Lalign

	/* --- main vector loop: 8 doubles (2 ymm) per iteration --- */
.Laligned:
	cmpq	$8, %rcx
	jb	.Ltail4

	.p2align	4
.Lloop8:
	vmovapd	(%rsi), %ymm0		/* aligned loads: pointer is 32-byte aligned */
	vmovapd	32(%rsi), %ymm2
	vmulpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovapd	%ymm0, (%rsi)
	vmovapd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	subq	$8, %rcx
	cmpq	$8, %rcx
	jae	.Lloop8

	/* --- 4-element remainder (one ymm) --- */
.Ltail4:
	cmpq	$4, %rcx
	jb	.Ltail2
	vmovapd	(%rsi), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovapd	%ymm0, (%rsi)
	addq	$32, %rsi
	subq	$4, %rcx

	/* --- 2-element remainder (one xmm) --- */
.Ltail2:
	cmpq	$2, %rcx
	jb	.Ltail1
	vmovupd	(%rsi), %xmm0
	vmulpd	%xmm1, %xmm0, %xmm0	/* xmm1 = [a, a] */
	vmovupd	%xmm0, (%rsi)
	addq	$16, %rsi
	subq	$2, %rcx

	/* --- single-element remainder --- */
.Ltail1:
	testq	%rcx, %rcx
	jz	.Lexit
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0	/* xmm1[0] = a */
	vmovsd	%xmm0, (%rsi)

.Lexit:
	vzeroupper
.Lret:
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
