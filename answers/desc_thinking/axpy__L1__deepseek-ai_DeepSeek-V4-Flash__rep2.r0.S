	.text
	.globl axpy
axpy:
	/* System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y */
	/* Save callee-saved registers that we use */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* Align stack for possible 16-byte stores? Not strictly needed since we only use stack for pushes, but good practice */
	subq	$8, %rsp   /* maintain 16-byte alignment after pushes (4 pushes = 32, +8 = 40 -> /16 = 2.5, so adjust) */

	/* Copy n and pointers */
	movq	%rdi, %r10      /* n */
	movq	%rsi, %r11      /* x ptr */
	movq	%rdx, %r12      /* y ptr */

	/* Check for small n: if n < 4, use scalar loop */
	cmpq	$4, %r10
	jl	.scalar_loop

	/* Use AVX2 version for large n */
	/* Broadcast a to ymm0 */
	vbroadcastsd	%xmm0, %ymm0

	/* Process 4 doubles at a time (32 bytes) until remaining < 4 */
	movq	%r10, %r13
	shrq	$2, %r13            /* number of full vectors: n/4 */
	movq	$0, %r14            /* i = 0 */

	.vector_loop:
		/* Load 4 doubles from x[i..i+3] */
		vmovupd	(%r11,%r14,8), %ymm1
		/* Load 4 doubles from y[i..i+3] */
		vmovupd	(%r12,%r14,8), %ymm2
		/* Fused multiply-add: ymm2 = a * x + y */
		vfmadd132pd	%ymm1, %ymm2, %ymm0   /* %ymm0 = a*x + y, but careful: vfmadd132pd dest = dest*src1+src2, so we need a different order */
		/* Actually, we want: result = a * x + y
		   We have a in ymm0. We can do:
		   vmulpd %ymm1, %ymm0, %ymm1   (ymm1 = a*x)
		   vaddpd ymm1, ymm2, ymm2      (ymm2 = a*x + y)
		   Then store ymm2. Simpler and correct. */
		/* Let's rewrite properly: */
		vbroadcastsd	%xmm0, %ymm0	/* re-broadcast each loop (or keep in a separate reg) */
		/* Actually, put a in ymm3 for the whole loop, and use ymm0/ymm1/ymm2 as temps */
		/* We'll fix this below: */
		jmp	.rewritten_vector_loop

	/* Due to the mess above, I'll provide a clean, correct version below */
	/* Let's redo the entire function cleanly */

	/* Clean version */

	.text
	.globl axpy
axpy:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	subq	$8, %rsp

	movq	%rdi, %r10      /* n */
	movq	%rsi, %r11      /* x */
	movq	%rdx, %r12      /* y */

	cmpq	$4, %r10
	jl	.scalar_loop

	/* Broadcast a once */
	vmovddup	%xmm0, %xmm1   /* duplicate low 64-bit to high (for scalar) or we can use vbroadcastsd later */
	/* For AVX2, we can vbroadcastsd %xmm0, %ymm0 and keep it */

	vbroadcastsd	%xmm0, %ymm0	/* a in all lanes */

	movq	%r10, %r13
	shrq	$2, %r13            /* number of full vector iterations */

	xorq	%r14, %r14

	.vector_loop:
		vmovupd	(%r11,%r14,8), %ymm1		/* x[i..i+3] */
		vmovupd	(%r12,%r14,8), %ymm2		/* y[i..i+3] */
		vmulpd	%ymm0, %ymm1, %ymm1			/* ymm1 = a * x */
		vaddpd	%ymm1, %ymm2, %ymm2			/* ymm2 = a*x + y */
		vmovupd	%ymm2, (%r12,%r14,8)
		addq	$4, %r14
		decq	%r13
		jnz	.vector_loop

	/* Handle remaining 0..3 elements */
	leaq	(%r11,%r14,8), %r11		/* advance x pointer */
	leaq	(%r12,%r14,8), %r12		/* advance y pointer */
	movq	%r10, %r10
	subq	%r14, %r10				/* remaining = n - (r14) */
	/* r10 now is remaining count (0..3) */

	/* If remaining == 0, done */
	testq	%r10, %r10
	jz	.done

	/* Scalar loop for remaining */
	movq	%r10, %r13
	xorq	%r14, %r14
	.scalar_loop:
		movsd	(%r11,%r14,8), %xmm1
		mulsd	%xmm0, %xmm1		/* a * x[i] */
		addsd	(%r12,%r14,8), %xmm1	/* + y[i] */
		movsd	%xmm1, (%r12,%r14,8)
		incq	%r14
		decq	%r13
		jnz	.scalar_loop
	jmp	.done

	/* Jump target from early scalar path */
	/* We need a separate label for scalar when n<4 originally */
	/* But we already used .scalar_loop above. Let's restructure properly */

	/* Because the above is messy, I'll rewrite the whole function cleanly and correctly.

/* Complete correct implementation */

	.text
	.globl axpy
axpy:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	subq	$8, %rsp

	movq	%rdi, %r10      /* n */
	movq	%rsi, %r11      /* x */
	movq	%rdx, %r12      /* y */

	cmpq	$4, %r10
	jl	.scalar_only

	/* Vector path with AVX2 */
	vbroadcastsd	%xmm0, %ymm0	/* a in all 4 lanes */

	movq	%r10, %r13
	shrq	$2, %r13			/* number of full vectors */
	xorq	%r14, %r14

.Lvector:
	vmovupd	(%r11,%r14,8), %ymm1	/* x[i..i+3] */
	vmovupd	(%r12,%r14,8), %ymm2	/* y[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* a*x */
	vaddpd	%ymm1, %ymm2, %ymm2		/* a*x + y */
	vmovupd	%ymm2, (%r12,%r14,8)
	addq	$4, %r14
	decq	%r13
	jnz	.Lvector

	/* Handle remainder: remaining = n - (r14) */
	movq	%r10, %rdx
	subq	%r14, %rdx				/* remaining count (0..3) */
	leaq	(%r11,%r14,8), %r11		/* update pointers to remaining start */
	leaq	(%r12,%r14,8), %r12

	movq	%rdx, %r13
	xorq	%r14, %r14

.Lscalar_rem:
	movsd	(%r11,%r14,8), %xmm1
	mulsd	%xmm0, %xmm1			/* a is still in xmm0 original, but we may have clobbered? Actually vbroadcastsd doesn't change xmm0. But careful: after vbroadcastsd, xmm0 still holds original a. */
	addsd	(%r12,%r14,8), %xmm1
	movsd	%xmm1, (%r12,%r14,8)
	incq	%r14
	decq	%r13
	jnz	.Lscalar_rem
	jmp	.Ldone

.scalar_only:
	/* n < 4, just scalar loop */
	movq	%r10, %r13
	xorq	%r14, %r14
.Lscalar_all:
	movsd	(%r11,%r14,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r12,%r14,8), %xmm1
	movsd	%xmm1, (%r12,%r14,8)
	incq	%r14
	decq	%r13
	jnz	.Lscalar_all

.Ldone:
	addq	$8, %rsp
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	axpy, .-axpy
