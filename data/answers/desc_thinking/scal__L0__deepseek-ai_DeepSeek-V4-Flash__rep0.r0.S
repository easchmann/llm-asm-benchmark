	.text
	.globl scal
	.type scal, @function

scal:
	/* System V: rdi = n, xmm0 = a, rsi = x */
	/* xmm0 contains the double, as a scalar */
	/* We'll broadcast a into a vector register, and use SIMD loops */
	
	/* Save callee-saved registers if we use them — we'll only use rdi, rsi, rcx, r8, r9, etc., which are caller-saved, so no saves needed */

	/* Check for small n: if n < 4, jump to scalar loop */
	cmpq	$4, %rdi
	jl	.Lscalar_loop

	/* Broadcast a into xmm1 (for AVX we could use ymm, but we'll use SSE for 2 doubles at a time or AVX for 4) */
	/* We have AVX2, so we can use ymm registers for 4 doubles per iteration. */
	/* Check if alignment? Not required, but we can just do unaligned loads/stores with vmovupd */

	/* Broadcast a into ymm1: we need 4 copies of a in a ymm register.
	   Use vbroadcastsd for that (AVX). */
	/* But vbroadcastsd takes a memory operand or xmm. We have a in xmm0. So: */
	/* We'll use vinsertf128 or just move to ymm0 from xmm0 and then broadcast. */
	vmovddup	%xmm0, %xmm0	/* duplicate within 128-bit */
	/* Now xmm0 has [a, a]. We need 4 copies. Use vinsertf128 from xmm0 to itself? */
	/* Simpler: use vbroadcastsd from xmm0 memory? Actually vbroadcastsd can take xmm as source (AVX2). 
	 * vbroadcastsd %xmm0, %ymm1  /* ymm1 = [a,a,a,a] */
	 */
	vbroadcastsd	%xmm0, %ymm1

	/* Now we can process 4 doubles at a time. */
	/* Loop counter: i = 0; while i < n-3 (i.e., we can do 4 at a time), process via vector */
	movq	%rdi, %rcx		/* n */
	subq	$4, %rcx		/* max i for vector loop = n-4 */
	xorl	%r8d, %r8d		/* i = 0 */
.Lvector_loop:
	vmovupd	(%rsi,%r8,8), %ymm2	/* load 4 doubles */
	vmulpd	%ymm1, %ymm2, %ymm2	/* multiply by a broadcasted */
	vmovupd	%ymm2, (%rsi,%r8,8)	/* store back */
	addq	$4, %r8
	cmpq	%r8, %rcx
	jg	.Lvector_loop

	/* After vector loop, r8 = i (multiple of 4) */
	/* Handle remaining elements: 0..3 possibly. */
	cmpq	%r8, %rdi
	je	.Ldone		/* if i == n, done */
	/* else we have tail. We can just do scalar loop for remaining */
	/* We do scalar from r8 to n-1 */
.Lscalar_loop:
	/* Here rdi = n, rsi = x, r8 = i (starting index) */
	/* Note: if we came from vector loop, r8 is already aligned to 4. 
	   If we jumped directly here, we need i=0. We'll handle by setting r8=0 if needed. */
	/* We'll unify: use r9 as loop index. */
	movq	%r8, %r9		/* if came from vector, that's i; else 0 */
	/* Actually if we jump here from start, r8 is 0 already because we cleared it? No, we cleared only in vector branch. But we can just set r9 = 0 before. */
	/* Better: we can have a separate tail loop. Let's restructure. */
	/* At entry, we have rdi=n, rsi=x, xmm0=a. We'll just use r10 as index. */
	/* We'll write a simple scalar loop for all n if we want, but we already have vector loop. 
	   To avoid confusion, we'll implement a clean version. */

	/* Let's rewrite more clearly. */
	/* Use r8 as i (start 0). */
	/* Scalar loop handles i from r8 to n-1. */
.Lscalar_loop:
	/* We might come here directly from start (n<4), in which case r8=0. */
	/* But we also come here after vector loop with r8 = multiple of 4. */
	/* Handle condition: if i >= n, jump to done. */
	cmpq	%r8, %rdi
	jle	.Ldone
	/* Load x[i] */
	movsd	(%rsi,%r8,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rsi,%r8,8)
	incq	%r8
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper	/* clean up ymm state */
	ret

	/* But we need to set r8=0 before scalar loop if we jump directly. Let's modify the initial check. */
	/* I'll restructure properly. */

	/* Actually the above code has issues: the vector loop uses r8 as index, and then we fall into scalar loop with r8 as is. That works. But if we jump directly to scalar_loop from the start (n<4), r8 is uninitialized. So we need to set r8=0 at function entry. Let's do that. */
	/* Let's rewrite from scratch. */

	/* Final version: */

	.text
	.globl scal
	.type scal, @function
scal:
	/* rdi=n, xmm0=a, rsi=x */
	xorl	%r8d, %r8d		/* i = 0 */
	cmpq	$4, %rdi
	jl	.Lscalar_loop		/* if n < 4, do scalar */

	/* broadcast a to ymm1 */
	vbroadcastsd	%xmm0, %ymm1

	/* vector loop: while i <= n-4 */
	movq	%rdi, %rcx
	subq	$4, %rcx		/* n-4 */
.Lvector_loop:
	vmovupd	(%rsi,%r8,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%r8,8)
	addq	$4, %r8
	cmpq	%r8, %rcx
	jge	.Lvector_loop		/* loop while i <= n-4? Actually we want i <= n-4, i.e., i+4 <= n. */
	/* if i <= n-4, we can still do one more. Our condition: compare rcx (n-4) with r8. 
	   If r8 <= n-4, we have at least 4 left. So jge (if n-4 >= r8) is correct. */
	/* After loop, r8 is the first index not processed by vector. */

	/* Now scalar tail loop from r8 to n-1 */
.Lscalar_loop:
	cmpq	%r8, %rdi
	jle	.Ldone
	movsd	(%rsi,%r8,8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, (%rsi,%r8,8)
	incq	%r8
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
