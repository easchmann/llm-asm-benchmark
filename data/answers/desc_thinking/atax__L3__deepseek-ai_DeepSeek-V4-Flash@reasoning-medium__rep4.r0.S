/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * Computes y = A^T * (A * x)
 * Uses tmp as scratch space for A*x.
 *
 * AT&T syntax, x86-64, System V calling convention.
 * Uses SSE2/AVX/AVX2 instructions.
 */

	.text
	.globl	atax
	.type	atax, @function

atax:
	/* Save callee-saved registers */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Store arguments in callee-saved registers */
	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* x */
	/* r8 = y (already there) */
	/* r9 = tmp (already there) */

	/* Compute row_stride = n * 8 (bytes) */
	movq	%r13, %r11
	shlq	$3, %r11		/* r11 = n * 8 */

	/* Compute vector loop limit = n - 4 */
	movq	%r13, %rbp
	subq	$4, %rbp		/* rbp = n - 4 */

	/* ---------- tmp = A * x ---------- */
	movq	$0, %rbx		/* i = 0 */
	movq	%r14, %r10		/* row_ptr = A */

.L1_outer:
	cmpq	%r12, %rbx		/* i < m ? */
	jge	.L1_outer_done

	/* accumulator = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %rsi		/* j = 0 */

	/* vector loop: while (j <= n-4) */
.L1_loop:
	cmpq	%rbp, %rsi
	jg	.L1_tail

	vmovupd	(%r10,%rsi,8), %ymm1	/* row[j..j+3] */
	vmovupd	(%r15,%rsi,8), %ymm2	/* x[j..j+3]   */
	vmulpd	%ymm2, %ymm1, %ymm1	/* row * x     */
	vaddpd	%ymm1, %ymm0, %ymm0	/* acc += row*x */

	addq	$4, %rsi
	jmp	.L1_loop

.L1_tail:
	/* horizontal reduce ymm0 -> xmm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* add high, low */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* sum all 4 */

	/* scalar tail: while (j < n) */
.L1_tail_loop:
	cmpq	%r13, %rsi
	jge	.L1_store

	vmovsd	(%r10,%rsi,8), %xmm1	/* row[j] */
	vmulsd	(%r15,%rsi,8), %xmm1, %xmm1 /* row[j] * x[j] */
	vaddsd	%xmm1, %xmm0, %xmm0	/* acc += row[j]*x[j] */
	incq	%rsi
	jmp	.L1_tail_loop

.L1_store:
	/* tmp[i] = acc */
	vmovsd	%xmm0, (%r9,%rbx,8)

	/* move to next row */
	addq	%r11, %r10		/* row_ptr += row_stride */
	incq	%rbx
	jmp	.L1_outer
.L1_outer_done:

	/* ---------- y = A^T * tmp ---------- */

	/* zero y first */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %rsi		/* j = 0 */

.L0_loop:
	cmpq	%rbp, %rsi
	jg	.L0_tail
	vmovupd	%ymm0, (%r8,%rsi,8)
	addq	$4, %rsi
	jmp	.L0_loop

.L0_tail:
	cmpq	%r13, %rsi
	jge	.L0_done
	vmovsd	%xmm0, (%r8,%rsi,8)
	incq	%rsi
	jmp	.L0_tail
.L0_done:

	/* outer loop over rows of A */
	movq	$0, %rbx		/* i = 0 */
	movq	%r14, %r10		/* row_ptr = A */

.L2_outer:
	cmpq	%r12, %rbx		/* i < m ? */
	jge	.L2_done

	/* broadcast tmp[i] */
	vmovsd	(%r9,%rbx,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2	/* ymm2 = [tmp[i]] * 4 */

	movq	$0, %rsi		/* j = 0 */

	/* vector loop: while (j <= n-4) */
.L2_loop:
	cmpq	%rbp, %rsi
	jg	.L2_tail

	vmovupd	(%r10,%rsi,8), %ymm1	/* row[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm1	/* row * tmp[i] */
	vmovupd	(%r8,%rsi,8), %ymm3	/* y[j..j+3] */
	vaddpd	%ymm3, %ymm1, %ymm1	/* y + row*tmp */
	vmovupd	%ymm1, (%r8,%rsi,8)	/* store back */

	addq	$4, %rsi
	jmp	.L2_loop

.L2_tail:
	cmpq	%r13, %rsi
	jge	.L2_next

.L2_tail_loop:
	vmovsd	(%r10,%rsi,8), %xmm1	/* row[j] */
	vmulsd	%xmm2, %xmm1, %xmm1	/* row[j] * tmp[i] */
	vmovsd	(%r8,%rsi,8), %xmm3	/* y[j] */
	vaddsd	%xmm3, %xmm1, %xmm1	/* y[j] + row*tmp */
	vmovsd	%xmm1, (%r8,%rsi,8)	/* store */
	incq	%rsi
	cmpq	%r13, %rsi
	jl	.L2_tail_loop

.L2_next:
	addq	%r11, %r10		/* row_ptr += row_stride */
	incq	%rbx
	jmp	.L2_outer
.L2_done:

	/* Restore callee-saved registers */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
