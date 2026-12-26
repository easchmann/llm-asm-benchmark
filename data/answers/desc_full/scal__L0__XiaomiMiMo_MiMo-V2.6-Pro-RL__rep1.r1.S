	.file	"scal.S"

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* System V AMD64 ABI:
	     %rdi  = n     (long)
	     %xmm0 = a     (double)
	     %rdx  = x     (double *)
	   x[i] = a * x[i] for i = 0 .. n-1, done in place.
	   Only caller-saved (volatile) registers are used:
	     integers: %rax, %rcx, %r8 ; SSE: %xmm0..%xmm3
	   No callee-saved register is touched, no call is made. */

	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do if n <= 0 */

	movq	%rdi, %rcx		/* rcx = n */
	xorl	%eax, %eax		/* rax = i = 0 */

	/* xmm1 = (a, a) for the packed loop; xmm0 keeps the scalar a */
	movsd	%xmm0, %xmm1
	unpcklpd %xmm1, %xmm1

	/* ---- main loop: 4 doubles (two 128-bit vectors) per iteration ---- */
	movq	%rcx, %r8
	shrq	$2, %r8			/* r8 = n / 4 */
	jz	.Ltail

	.p2align 4
.Lloop4:
	movupd	(%rdx,%rax,8), %xmm2
	movupd	16(%rdx,%rax,8), %xmm3
	mulpd	%xmm1, %xmm2
	mulpd	%xmm1, %xmm3
	movupd	%xmm2, (%rdx,%rax,8)
	movupd	%xmm3, 16(%rdx,%rax,8)
	addq	$4, %rax
	decq	%r8
	jnz	.Lloop4

	/* ---- scalar tail: remaining 0..3 elements (untouched if none) ---- */
.Ltail:
	cmpq	%rcx, %rax
	jae	.Ldone
	.p2align 4
.Lloop1:
	movsd	(%rdx,%rax,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jb	.Lloop1

.Ldone:
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
