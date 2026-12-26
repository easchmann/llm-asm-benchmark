/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * Inclusive 64-bit signed prefix sum: out[i] = sum(a[0..i]), 0 <= i < n.
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = out
 * Uses AVX2 only (256-bit, 4 x long per vector). No calls, no stack frame,
 * no callee-saved registers touched.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
	.p2align	4
prefix_sum:
	.cfi_startproc

	/* defensive guard: n <= 0 -> do nothing */
	cmpq	$0, %rdi
	jle	.Lexit

	xorl	%eax, %eax		/* %rax = carry = sum(a[0..i-1]) = 0 */
	xorl	%r8d, %r8d		/* %r8  = element index i = 0 */
	movq	%rdi, %rcx
	shrq	$2, %rcx		/* %rcx = n >>> 2 = full 4-element blocks */
	movq	%rdi, %r9
	andq	$3, %r9			/* %r9  = n & 3 = leftover elements */

	testq	%rcx, %rcx		/* pre-test: skip vector loop if none */
	jz	.Ltail

	.p2align	4
.Lvec_loop:
	/* x = a[i .. i+3] (unaligned: only 8-byte alignment is guaranteed) */
	vmovdqu	(%rsi,%r8,8), %ymm0

	/* ---- stage 1 of the in-block inclusive scan (shift 1 lane) ---- */
	vpermq	$0x93, %ymm0, %ymm1	/* [x3, x0, x1, x2] */
	vpaddq	%ymm0, %ymm1, %ymm2	/* [junk, x0+x1, x1+x2, x2+x3] */
	vpblendd $0x03, %ymm0, %ymm2, %ymm2
					/* s1 = [x0, x0+x1, x1+x2, x2+x3] */

	/* ---- stage 2 (shift 2 lanes) ---- */
	vpermq	$0x44, %ymm2, %ymm3	/* [-, -, s1_0, s1_1] for lanes 2,3 */
	vpaddq	%ymm2, %ymm3, %ymm4	/* lanes 2,3 = s1_2+s1_0, s1_3+s1_1 */
	vpblendd $0xF0, %ymm4, %ymm2, %ymm4
					/* s2 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3] */

	/* ---- add the running carry to every lane ---- */
	vmovq	%rax, %xmm6
	vpbroadcastq %xmm6, %ymm5	/* ymm5 = broadcast(carry) */
	vpaddq	%ymm4, %ymm5, %ymm4	/* ymm4 = out[i .. i+3] */

	/* ---- store 4 results (32 bytes) ---- */
	vmovdqu	%ymm4, (%rdx,%r8,8)

	/* ---- carry out = lane 3 = sum(a[0 .. i+3]) ---- */
	vpermq	$0xFF, %ymm4, %ymm4	/* broadcast lane 3 */
	vmovq	%xmm4, %rax

	addq	$4, %r8			/* i += 4 */
	decq	%rcx
	jnz	.Lvec_loop

/* here: %r8 = (n & ~3), %rax = sum(a[0 .. %r8-1]) */
.Ltail:
	testq	%r9, %r9		/* exactly 0..3 iterations */
	jz	.Lexit

.Ltail_loop:
	movq	(%rsi,%r8,8), %r10	/* load a[i] */
	addq	%r10, %rax		/* carry += a[i] */
	movq	%rax, (%rdx,%r8,8)	/* out[i] = carry */
	addq	$1, %r8
	decq	%r9
	jnz	.Ltail_loop

.Lexit:
	ret
	.cfi_endproc
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
