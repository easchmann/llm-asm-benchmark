/*
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * y = M *x, M given in CSR (nrows x ncols).
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
 * AVX2 (gather) vector core + VEX-encoded SSE2/AVX scalar tail.
 * Leaf function: no calls, no stack spills, no memory writes besides y[].
 *
 * Register map:
 *   %rbx = x (fixed)      %r12 = col (fixed)   %r13 = val (fixed)
 *   %r14 = rowptr cursor  %r15 = y cursor      %r11 = rows left
 *   %rax,%rdx,%rsi,%r10  per-row temporaries
 *   ymm0 = 4-wide accumulator, xmm1 = scalar tail sum
 */

	.text
	.globl	spmv
	.type	spmv,@function
spmv:
	/* %rdi=nrows %rsi=ncols %rdx=rowptr %rcx=col %r8=val %r9=x,
	   y is the 7th argument => 8(%rsp) on entry.
	   Read y before any push (pushes change that offset).          */
	movq	8(%rsp), %rax		/* y */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%r9,  %rbx		/* rbx = x                */
	movq	%rcx, %r12		/* r12 = col              */
	movq	%r8,  %r13		/* r13 = val              */
	movq	%rdx, %r14		/* r14 = rowptr cursor    */
	movq	%rax, %r15		/* r15 = y cursor         */
	movq	%rdi, %r11		/* r11 = rows_left        */

	/* ncols is never needed: col[] is valid by contract.            */
	testq	%r11, %r11
	jle	.Ldone			/* defensive: nrows >= 1 assumed */

	.p2align 4
.Lrow:
	movq	(%r14), %rax		/* start = rowptr[i]      */
	movq	8(%r14), %r10		/* end   = rowptr[i+1]    */
	subq	%rax, %r10		/* n = end - start        */
	leaq	(%r12,%rax,8), %rdx	/* &col[start]            */
	leaq	(%r13,%rax,8), %rsi	/* &val[start]            */

	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator     */
	vxorpd	%xmm1, %xmm1, %xmm1	/* scalar tail sum        */

	testq	%r10, %r10
	jle	.Lreduce		/* empty row -> y[i] = +0.0 */
	cmpq	$4, %r10
	jb	.Ltail			/* 1..3 nonzeros: skip vector loop */

	.p2align 4
.Lvec:					/* 4 nonzeros per iteration */
	vpcmpeqq	%ymm5, %ymm5, %ymm5	/* all-ones gather mask (gather zeroes it) */
	vmovdqu		(%rdx), %ymm2		/* 4x column indices (long) */
	/* ymm3 = 4 x[col[k]] elements, gathered at (x, ymm2, 8) */
	vpgatherqpd	%ymm5, (%rbx,%ymm2,8), %ymm3
	vmovdqu		(%rsi), %ymm4		/* 4x matrix values */
	vmulpd		%ymm4, %ymm3, %ymm3
	vaddpd		%ymm3, %ymm0, %ymm0
	addq		$32, %rdx		/* 4 entries * 8 bytes */
	addq		$32, %rsi
	subq		$4, %r10
	cmpq		$4, %r10
	jae		.Lvec			/* 0..3 elements left */

.Ltail:
	testq	%r10, %r10
	jz	.Lreduce
	.p2align 4
.Ltloop:				/* scalar remainder loop */
	movq	(%rdx), %rax		/* column index          */
	vmovsd	(%rsi), %xmm2		/* matrix value          */
	vmulsd	(%rbx,%rax,8), %xmm2, %xmm2	/* * x[col[k]]   */
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%r10
	jnz	.Ltloop

.Lreduce:				/* horizontal reduction of ymm0 + tail */
	vextractf128	$1, %ymm0, %xmm2	/* high 128 bits       */
	vaddpd		%xmm2, %xmm0, %xmm0	/* (a0+a2, a1+a3)      */
	vpermilpd	$1, %xmm0, %xmm2	/* swap the two lanes  */
	vaddsd		%xmm2, %xmm0, %xmm0	/* full sum in lane 0  */
	vaddsd		%xmm1, %xmm0, %xmm0	/* + scalar tail sum   */
	vmovsd		%xmm0, (%r15)		/* y[i]                */

	addq	$8, %r14		/* next rowptr entry      */
	addq	$8, %r15		/* next y element         */
	decq	%r11
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
