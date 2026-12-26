/* dot - x86-64 assembly implementation using AVX */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention */

	.text
	.globl dot
	.type dot, @function

dot:
	/* Arguments:
	   rdi = n (long)
	   rsi = x (const double *)
	   rdx = y (const double *)
	   Return: xmm0 = result (double)
	*/

	/* Save the pointer arguments to local registers */
	movq	%rdi, %rax       /* rax = n */
	movq	%rsi, %rcx       /* rcx = x */
	movq	%rdx, %rdi       /* rdi = y */

	/* Compute n & ~3 (multiple of 4) */
	andq	$-4, %rax        /* rax = n & -4 (number of elements for vector loop) */

	/* Initialize accumulator */
	vxorpd	%ymm0, %ymm0     /* ymm0 = 0 */

	/* Vector loop: process 4 doubles at a time */
	movq	$0, %r8          /* i = 0 (element index) */
	movq	%rax, %r9        /* r9 = n & -4 (loop bound) */

	/* Loop: while i < rax, step by 4 */
.Lvector_loop:
	cmpq	%rax, %r8
	jge	.Lvector_done

	/* Load 4 doubles from x and y */
	leaq	(,%r8,8), %r10    /* r10 = i * 8 (byte offset) */
	vmovupd	(%rcx,%r10), %ymm1   /* ymm1 = x[i..i+3] */
	vmovupd	(%rdi,%r10), %ymm2   /* ymm2 = y[i..i+3] */

	/* Multiply and accumulate */
	vmulpd	%ymm2, %ymm1, %ymm1   /* ymm1 = x[i..i+3] * y[i..i+3] */
	vaddpd	%ymm1, %ymm0, %ymm0   /* ymm0 += product */

	addq	$4, %r8          /* i += 4 */
	jmp	.Lvector_loop

.Lvector_done:

	/* Reduce ymm0 to a scalar in xmm0 */
	/* Extract upper 128 bits and add to lower 128 bits */
	vextractf128	$1, %ymm0, %xmm1  /* xmm1 = upper 128 bits of ymm0 */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = lower + upper */

	/* Now xmm0 has two doubles; add them together */
	vpermilpd	$0x01, %xmm0, %xmm1  /* xmm1 = swap lanes of xmm0 */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = sum of both lanes */

	/* Scalar loop for remaining elements (if any) */
	movq	%rax, %r8        /* r8 = start index for scalar loop (= n & -4) */
	movq	%rax, %r9        /* r9 = n (total elements) */

	/* Restore original n for comparison */
	movq	%rdx, %r10       /* temporary, will reload */
	/* We need original n, but we overwrote it. Let me reconsider... */

	/* Actually, let me restructure. Let me save original n first. */

	/* Let me restart with a cleaner approach */

/* Restart the function with cleaner structure */

dot:
	/* Arguments:
	   rdi = n (long)
	   rsi = x (const double *)
	   rdx = y (const double *)
	   Return: xmm0 = result (double)
	*/

	/* Save all arguments */
	movq	%rdi, %r8        /* r8 = n */
	movq	%rsi, %r9        /* r9 = x */
	movq	%rdx, %r10       /* r10 = y */

	/* Compute vector loop bound: n & ~3 */
	movq	%r8, %rax
	andq	$-4, %rax        /* rax = n & -4 */

	/* Initialize accumulator to zero */
	vxorpd	%ymm0, %ymm0     /* ymm0 = 0 */

	/* Vector loop: process 4 doubles at a time */
	movq	$0, %rcx         /* rcx = i (element index) */
	cmpq	%rax, %rcx
	jge	.Lvector_done

.Lvector_loop:
	/* Offset = i * 8 */
	leaq	(,%rcx,8), %rdx   /* rdx = byte offset */

	/* Load 4 doubles from x and y */
	vmovupd	(%r9,%rdx), %ymm1   /* ymm1 = x[i..i+3] */
	vmovupd	(%r10,%rdx), %ymm2  /* ymm2 = y[i..i+3] */

	/* Multiply and accumulate */
	vmulpd	%ymm2, %ymm1, %ymm1   /* ymm1 = x*y */
	vaddpd	%ymm1, %ymm0, %ymm0   /* ymm0 += ymm1 */

	addq	$4, %rcx         /* i += 4 */
	cmpq	%rax, %rcx
	jl	.Lvector_loop

.Lvector_done:

	/* Reduce ymm0 to scalar in xmm0 */
	vextractf128	$1, %ymm0, %xmm1  /* xmm1 = upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = lower + upper */

	/* Add the two doubles in xmm0 */
	vpermilpd	$0x01, %xmm0, %xmm1  /* xmm1 = swapped lanes */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = sum of both */

	/* Scalar loop for remaining elements */
	movq	%rax, %rcx       /* rcx = start of scalar region (= n & -4) */
	cmpq	%r8, %rcx
	jge	.Lscalar_done

.Lscalar_loop:
	/* Offset = i * 8 */
	leaq	(,%rcx,8), %rdx   /* rdx = byte offset */

	/* Load, multiply, add */
	vmovsd	(%r9,%rdx), %xmm1   /* xmm1 = x[i] */
	vmovsd	(%r10,%rdx), %xmm2  /* xmm2 = y[i] */
	vmulpd	%xmm2, %xmm1, %xmm1   /* xmm1 = x[i] * y[i] */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 += product */

	addq	$1, %rcx         /* i += 1 */
	cmpq	%r8, %rcx
	jl	.Lscalar_loop

.Lscalar_done:

	/* Ensure transition back to legacy mode (optional but good practice) */
	vzeroupper

	/* Result is in xmm0 */
	ret

	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
