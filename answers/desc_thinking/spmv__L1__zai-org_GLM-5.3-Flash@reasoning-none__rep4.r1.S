/*
 * spmv -- compressed sparse row (CSR) matrix-vector product.
 *
 *   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 *   y[i] = sum over k in [rowptr[i], rowptr[i+1]) of val[k] * x[col[k]]
 *   (empty rows produce 0.0; y's initial contents are ignored)
 *
 * GNU as, AT&T syntax, x86-64 System V ABI.  Uses AVX/AVX2 (an all-ones
 * vpcmpeqd mask makes the gather take every lane).
 *
 * Register map on entry:
 *   %rdi = nrows    %rsi = ncols (not needed further)   %rdx = rowptr
 *   %rcx = col      %r8  = val                          %r9  = x
 *   7th argument (y) is on the stack: with one push made below it
 *   sits at 16(%rsp).
 *
 * Working registers:
 *   %rdi row countdown   %rdx &rowptr[i+1]   %r12 rowptr[i+1] (next k0)
 *   %rcx ->col[k0]       %r8  ->val[k0]      %r9  x (base)
 *   %r11 ->y[i]          %rsi nonzeros left  %rax/%r10 %ymm4..6 scratch
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	pushq	%r12			/* callee-saved: next row's k0 */
	movq	16(%rsp), %r11		/* %r11 = y (7th arg, on the stack) */

	/* The first row starts at offset rowptr[0], which is not
	   necessarily 0; skip over it right away, and advance %rdx so
	   that inside the loop (%rdx) is rowptr[i+1] for row i. */
	movq	(%rdx), %r12		/* k0 = rowptr[0] */
	leaq	(%rcx,%r12,8), %rcx	/* col  += k0 (longs are 8 bytes) */
	leaq	(%r8,%r12,8), %r8	/* val  += k0 (doubles are 8 bytes) */
	addq	$8, %rdx		/* %rdx -> &rowptr[1] */

	vpcmpeqd %ymm15, %ymm15, %ymm15	/* gather mask: all lanes enabled */

	.p2align 5
.Lrow:					/* ---- one row (r12 = rowptr[i]) ---- */
	movq	(%rdx), %rax		/* k1 = rowptr[i+1] */
	addq	$8, %rdx		/* %rdx -> &rowptr[i+2] */
	subq	%r12, %rax		/* nk = k1 - k0  (%r12 still old k0) */
	addq	%rax, %r12		/* %r12 = k0 + nk = k1 = next row's k0 */
	movq	%rax, %rsi		/* remaining nonzeros = nk */

	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 = 0 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* acc1 = 0 (second accumulator) */

	cmpq	$8, %rsi
	jb	.Lmerge
.L8loop:				/* ---- 8 nonzeros per iteration ---- */
	vmovupd	(%rcx), %ymm4		/* col[k .. k+3]   (4 x long) */
	vgatherqpd %ymm15, (%r9,%ymm4,8), %ymm5 /* { x[col[k]] .. x[col[k+3]] } */
	vmovupd	(%r8), %ymm6		/* val[k .. k+3] */
	vmulpd	%ymm6, %ymm5, %ymm5	/* products */
	vaddpd	%ymm5, %ymm0, %ymm0	/* acc0 += products */

	vmovupd	32(%rcx), %ymm4		/* col[k+4 .. k+7] */
	vgatherqpd %ymm15, (%r9,%ymm4,8), %ymm5
	vmovupd	32(%r8), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1	/* acc1 += products */

	addq	$64, %rcx
	addq	$64, %r8
	subq	$8, %rsi
	cmpq	$8, %rsi
	jae	.L8loop
.Lmerge:
	vaddpd	%ymm1, %ymm0, %ymm0	/* fold second accumulator */
	cmpq	$4, %rsi
	jb	.Ltail
.L4loop:				/* ---- 4 nonzeros per iteration ---- */
	vmovupd	(%rcx), %ymm4		/* col[k .. k+3] */
	vgatherqpd %ymm15, (%r9,%ymm4,8), %ymm5 /* x[col[k..k+3]] */
	vmovupd	(%r8), %ymm6		/* val[k .. k+3] */
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.L4loop
.Ltail:					/* ---- 0..3 nonzeros left ---- */
	testq	%rsi, %rsi
	jz	.Lstore
.Ltail_loop:
	vmovsd	(%r8), %xmm2		/* val[k] */
	movq	(%rcx), %r10		/* col[k] */
	vmulsd	(%r9,%r10,8), %xmm2, %xmm2 /* val[k] * x[col[k]] */
	vaddsd	%xmm2, %xmm0, %xmm0	/* acc += product */
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rsi
	jnz	.Ltail_loop
.Lstore:
	/* horizontal sum of the four accumulator lanes -> y[i] */
	vextractf128 $0x1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $0x1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	addq	$8, %r11

	decq	%rdi			/* next row */
	jnz	.Lrow

	vzeroupper
	popq	%r12
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack, "", @progbits
