/* spmv for x86-64 Linux, GAS/AT&T, System V ABI.
 *
 * CSR sparse matrix-vector product: y = M x.
 *
 * Register use:
 *   rdi = rows remaining          rdx = rowptr cursor
 *   rcx = col base                r8  = val base
 *   r9  = x base                  rsi = ncols (unused, left untouched)
 *   rbx = write cursor into y     (callee-saved, pushed)
 *   r12 = one-past-end of row in val   (callee-saved, pushed)
 *   r13 = col cursor of row            (callee-saved, pushed)
 *   r14 = val cursor of row            (callee-saved, pushed)
 *   ymm0 = per-row vector accumulator (4 doubles)
 *   ymm1 = val chunk / products
 *   xmm2/3 = raw qword col indices    xmm4 = packed dword indices
 *   ymm5 = gathered x values          xmm5 = scalar tail accumulator
 *   ymm6 = gather mask working copy   ymm7 = pristine all-ones mask
 *   xmm8/9 = index-range check scratch
 *
 * Notes on fixes vs. the original plan:
 *  - The scalar tail must NOT accumulate with VEX vaddsd into ymm0:
 *    every VEX.128 write zeroes bits 255:128 of the destination, which
 *    would destroy the vector partial sums in the upper half of ymm0.
 *    The tail therefore accumulates in a separate register (xmm5) and is
 *    merged after the horizontal reduction of ymm0.
 *  - The index-range check rejects every qword with any bit set in
 *    bits 63..31 (vpsrlq $31), i.e. exactly 0 <= j < 2^31, so a huge
 *    index like 2^31 can never leak through as a negative dword.
 *  - Alignment: no array alignment is assumed; all memory accesses are
 *    unaligned. No calls are made, so stack alignment is irrelevant.
 */
	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	movq	40(%rsp), %rbx		/* y is the first stack argument */

	/* ymm7 = all-ones mask for the gathers (built once) */
	vxorps	%ymm7, %ymm7, %ymm7
	vcmppd	$0, %ymm7, %ymm7, %ymm7

.Lrow:
	vxorps	%ymm0, %ymm0, %ymm0	/* clear the row accumulator */
	movq	(%rdx), %r10		/* start = rowptr[i]   */
	movq	8(%rdx), %r11		/* end   = rowptr[i+1] */
	addq	$8, %rdx
	leaq	(%r8,%r10,8), %r14	/* &val[start]             */
	leaq	(%r8,%r11,8), %r12	/* one past end of row     */
	leaq	(%rcx,%r10,8), %r13	/* &col[start]             */

	movq	%r12, %rax
	subq	%r14, %rax		/* bytes of row remaining  */
	cmpq	$32, %rax
	jl	.Ltail			/* fewer than 4 nonzeros   */

.Lvec:
	vmovdqu	(%r13), %xmm2		/* j0, j1  (raw longs)     */
	vmovdqu	16(%r13), %xmm3		/* j2, j3                  */
	/* keep only indices in [0, 2^31): (j >> 31) must be 0 */
	vpsrlq	$31, %xmm2, %xmm8
	vpsrlq	$31, %xmm3, %xmm9
	vpor	%xmm9, %xmm8, %xmm8
	vptest	%xmm8, %xmm8
	jne	.Ltail			/* wide indices -> scalar  */
	/* pack dword indices [j0 j2 j1 j3] -> [j0 j1 j2 j3] */
	vpunpckldq %xmm3, %xmm2, %xmm4
	vpshufd	$0xd8, %xmm4, %xmm4
	vmovaps	%ymm7, %ymm6		/* fresh copy; gather clobbers it */
	vgatherdpd %ymm6, (%r9,%xmm4,8), %ymm5   /* x[j0..j3] */
	vmovupd	(%r14), %ymm1		/* four val[k]             */
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r14
	addq	$32, %r13
	movq	%r12, %rax
	subq	%r14, %rax
	cmpq	$32, %rax
	jge	.Lvec

.Ltail:
	vxorps	%xmm5, %xmm5, %xmm5	/* scalar accumulator (also for fallback) */
	cmpq	%r12, %r14
	jae	.Ldone
.Ltailloop:
	vmovsd	(%r14), %xmm1		/* val[k]                  */
	movq	(%r13), %r10		/* col[k] (full 64 bits)   */
	vmovsd	(%r9,%r10,8), %xmm2	/* x[col[k]]               */
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5
	addq	$8, %r14
	addq	$8, %r13
	cmpq	%r12, %r14
	jb	.Ltailloop

.Ldone:
	/* horizontal reduction of the vector partial sums */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* {p0+p2, p1+p3}          */
	vpermilpd $1, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* full vector-part sum    */
	vaddsd	%xmm5, %xmm0, %xmm0	/* add scalar tail part    */
	vmovsd	%xmm0, (%rbx)		/* y[i] (0.0 for empty rows) */
	addq	$8, %rbx
	decq	%rdi
	jne	.Lrow

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spmv, .-spmv
