/* trmv: y = L_lower * x   (call-id: 572805)
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Row-major L, only j <= i used:
 *   for i: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rsi, %r8		/* r8  = pointer to current row     */
	xorl	%r9d, %r9d		/* r9  = i                          */
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 = row stride in bytes (n*8)  */

	.p2align 4
.Lrow:
	leaq	1(%r9), %r11		/* r11 = len = i+1                  */
	vxorpd	%xmm2, %xmm2, %xmm2	/* clears ymm2                      */
	vxorpd	%xmm3, %xmm3, %xmm3	/* clears ymm3                      */
	xorl	%eax, %eax		/* rax = j                          */

	/* ---- main loop: 8 doubles per iteration ---- */
	movq	%r11, %rsi
	subq	$8, %rsi		/* rsi = len - 8                    */
	js	.Lskip8

	.p2align 4
.L8:
	vmovupd	(%r8,%rax,8), %ymm4
	vmovupd	32(%r8,%rax,8), %ymm5
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rax
	cmpq	%rsi, %rax
	jle	.L8
.Lskip8:

	/* ---- at most one 4-wide block ---- */
	movq	%r11, %rsi
	subq	$4, %rsi		/* rsi = len - 4                    */
	js	.Lskip4
	cmpq	%rsi, %rax
	jg	.Lskip4
	vmovupd	(%r8,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax
.Lskip4:

	/* ---- horizontal reduction of ymm2 + ymm3 ---- */
	vaddpd		%ymm3, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd		%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd		%xmm3, %xmm2, %xmm2

	/* ---- scalar tail (0..3 elements) ---- */
	.p2align 4
.Ltail:
	cmpq	%r11, %rax
	jge	.Lstore
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	incq	%rax
	jmp	.Ltail

.Lstore:
	vmovsd	%xmm2, (%rcx,%r9,8)
	addq	%r10, %r8		/* next row                         */
	incq	%r9
	cmpq	%rdi, %r9
	jl	.Lrow

	vzeroupper
.Ldone:
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
