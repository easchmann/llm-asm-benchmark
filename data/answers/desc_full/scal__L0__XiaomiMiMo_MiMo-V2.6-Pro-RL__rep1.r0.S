	.file	"scal.S"

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* System V AMD64 arguments:
	     %rdi  = n  (long)
	     %xmm0 = a  (double)
	     %rdx  = x  (double *)
	   Only caller-saved registers are used, so no save/restore is needed. */

	testq	%rdi, %rdi
	jle	.Lexit			/* nothing to do if n <= 0 */

	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = (a, a, a, a) */

	movq	%rdi, %rcx		/* rcx = n */
	xorl	%eax, %eax		/* rax = i = 0 */

	cmpq	$4, %rcx
	jb	.Lscalar		/* n < 4: scalar path handles everything */

	/* ---- main vector loop: 8 doubles (2 ymm) per iteration ---- */
	movq	%rcx, %r8
	shrq	$3, %r8			/* r8 = n / 8 */
	jz	.Lvec4

	.p2align 4
.Lloop8:
	vmovupd	(%rdx,%rax,8),    %ymm1
	vmovupd	32(%rdx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm1, (%rdx,%rax,8)
	vmovupd	%ymm2, 32(%rdx,%rax,8)
	addq	$8, %rax
	decq	%r8
	jnz	.Lloop8

.Lvec4:
	/* one extra 4-element chunk if at least 4 elements remain */
	leaq	4(%rax), %r9
	cmpq	%rcx, %r9
	ja	.Lscalar		/* fewer than 4 left */
	vmovupd	(%rdx,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	addq	$4, %rax

	/* ---- scalar tail: remaining 0..3 (or all of them if n < 4) ---- */
.Lscalar:
	cmpq	%rcx, %rax
	jae	.Lexit
	leaq	(%rdx,%rax,8), %r9	/* r9 = &x[i] */
	movq	%rcx, %r8
	subq	%rax, %r8		/* r8 = n - i  (>= 1) */
	.p2align 4
.Lloop1:
	vmulsd	(%r9), %xmm0, %xmm1	/* xmm0's low 64 bits still hold a */
	vmovsd	%xmm1, (%r9)
	addq	$8, %r9
	decq	%r8
	jnz	.Lloop1

.Lexit:
	vzeroupper			/* avoid AVX/SSE transition penalties */
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
