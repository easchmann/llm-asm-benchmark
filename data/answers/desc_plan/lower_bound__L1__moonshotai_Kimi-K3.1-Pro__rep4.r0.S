	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	movq	%rdx, %r9
	cmpq	$4, %r9
	jb	.Lscalar_entry

	/* r10 = largest power of two not exceeding n. */
	movq	$1, %r10
.Linitial_step:
	movq	%rdi, %rax
	subq	%r10, %rax
	cmpq	%r10, %rax
	jl	.Linitial_step_done
	addq	%r10, %r10
	jmp	.Linitial_step
.Linitial_step_done:

	/* ymm2 = n in every lane, ymm3 = 1 in every lane. */
	vmovq	%rdi, %xmm2
	vpbroadcastq	%xmm2, %ymm2
	movl	$1, %eax
	vmovq	%rax, %xmm3
	vpbroadcastq	%xmm3, %ymm3

.Lvector_batch:
	vmovdqu	(%rcx), %ymm1
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r10, %r11

.Lvector_step:
	/* Broadcast the current step and form step - 1. */
	vmovq	%r11, %xmm4
	vpbroadcastq	%xmm4, %ymm4
	vpsubq	%ymm3, %ymm4, %ymm5

	/* remaining = n - base; valid iff remaining > step - 1. */
	vpsubq	%ymm0, %ymm2, %ymm6
	vpcmpgtq	%ymm5, %ymm6, %ymm7

	/* probe = base + step - 1, replaced by zero in invalid lanes. */
	vpaddq	%ymm5, %ymm0, %ymm6
	vpand	%ymm7, %ymm6, %ymm6

	/* Preserve the validity mask because gather consumes its copy. */
	vmovdqa	%ymm7, %ymm8
	vpgatherqq	%ymm8, (%rsi,%ymm6,8), %ymm9

	/* Advance only when the probe is valid and sorted[probe] < key. */
	vpcmpgtq	%ymm9, %ymm1, %ymm10
	vpand	%ymm7, %ymm10, %ymm10
	vpand	%ymm10, %ymm4, %ymm11
	vpaddq	%ymm11, %ymm0, %ymm0

	shrq	$1, %r11
	jnz	.Lvector_step

	vmovdqu	%ymm0, (%r8)
	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %r9
	cmpq	$4, %r9
	jae	.Lvector_batch

	vzeroupper

.Lscalar_entry:
	testq	%r9, %r9
	je	.Lreturn

.Lscalar_query:
	movq	(%rcx), %r11
	xorl	%eax, %eax              /* lo = 0 */
	movq	%rdi, %r10              /* hi = n */

.Lscalar_search:
	cmpq	%r10, %rax
	jae	.Lscalar_store

	movq	%r10, %rdx
	subq	%rax, %rdx
	shrq	$1, %rdx
	addq	%rax, %rdx              /* mid = lo + (hi - lo) / 2 */

	cmpq	%r11, (%rsi,%rdx,8)
	jl	.Lscalar_advance
	movq	%rdx, %r10              /* sorted[mid] >= key: hi = mid */
	jmp	.Lscalar_search

.Lscalar_advance:
	leaq	1(%rdx), %rax           /* sorted[mid] < key: lo = mid + 1 */
	jmp	.Lscalar_search

.Lscalar_store:
	movq	%rax, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r9
	jnz	.Lscalar_query

.Lreturn:
	ret
	.size lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
