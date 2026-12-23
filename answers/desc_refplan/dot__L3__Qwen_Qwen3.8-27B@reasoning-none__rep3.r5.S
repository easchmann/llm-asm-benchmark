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

	/* Save all arguments to callee-saved-like temp registers */
	movq	%rdi, %r8        /* r8 = n */
	movq	%rsi, %r9        /* r9 = x */
	movq	%rdx, %r10       /* r10 = y */

	/* Compute vector loop bound: n & ~3 */
	movq	%r8, %rax
	andq	$-4, %rax        /* rax = n & -4 */

	/* Initialize accumulator to zero */
	vzeroupper
	vxorpd	%xmm0, %xmm0     /* xmm0 = 0, this zero-extends to ymm0 in AVX */

	/* Vector loop: process 4 doubles at a time */
	movq	$0, %rcx         /* rcx = i (element index) */

.Lvector_loop:
	cmpq	%rax, %rcx
	jge	.Lvector_done

	/* Offset = i * 8 */
	leaq	(,%rcx,8), %rdx   /* rdx = byte offset */

	/* Load 4 doubles from x and y */
	vmovupd	(%r9,%rdx), %ymm1   /* ymm1 = x[i..i+3] */
	vmovupd	(%r10,%rdx), %ymm2  /* ymm2 = y[i..i+3] */

	/* Multiply and accumulate */
	vmulpd	%ymm2, %ymm1, %ymm1   /* ymm1 = x*y */
	vaddpd	%ymm1, %ymm0, %ymm0   /* ymm0 += ymm1 */

	addq	$4, %rcx         /* i += 4 */
	jmp	.Lvector_loop

.Lvector_done:

	/* Reduce ymm0 to scalar in xmm0 */
	vextractf128	$1, %ymm0, %xmm1  /* xmm1 = upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = lower + upper */

	/* Add the two doubles in xmm0 */
	vpermilpd	$0x01, %xmm0, %xmm1  /* xmm1 = swapped lanes */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 = sum of both */

	/* Scalar loop for remaining elements */
	movq	%rax, %rcx       /* rcx = start of scalar region (= n & -4) */

.Lscalar_loop:
	cmpq	%r8, %rcx
	jge	.Lscalar_done

	/* Offset = i * 8 */
	leaq	(,%rcx,8), %rdx   /* rdx = byte offset */

	/* Load, multiply, add */
	vmovsd	(%r9,%rdx), %xmm1   /* xmm1 = x[i] */
	vmovsd	(%r10,%rdx), %xmm2  /* xmm2 = y[i] */
	vmulpd	%xmm2, %xmm1, %xmm1   /* xmm1 = x[i] * y[i] */
	vaddpd	%xmm1, %xmm0, %xmm0   /* xmm0 += product */

	addq	$1, %rcx         /* i += 1 */
	jmp	.Lscalar_loop

.Lscalar_done:

	/* Ensure transition back to legacy mode */
	vzeroupper

	/* Result is in xmm0 */
	ret

	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
