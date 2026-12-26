/*
 *  void scal(long n, double a, double *x);
 *
 *  System V AMD64:   n   = %rdi
 *                    a   = %xmm0
 *                    x   = %rdx
 *
 *  Updates x[] in place:  x[i] = a * x[i],  i = 0 .. n-1.
 */

	.file	"scal.S"

	.text
	.globl	scal
	.type	scal, @function
	.p2align 4
scal:
	/* fast dispatch on the cached feature word (0 = not yet checked) */
	movzbl	.Lchip(%rip), %eax
	testl	%eax, %eax
	jne	.Ldispatch

	/* ---- one-time CPUID/XGETBV check, uses no AVX instructions ---- */
	movq	%rdx, %r11		/* cpuid destroys %edx		*/
	pushq	%rbx			/* cpuid destroys %ebx		*/
	xorl	%eax, %eax
	cpuid				/* %eax = highest basic leaf	*/
	cmpl	$7, %eax
	jb	.Lno_avx2
	movl	$1, %eax
	cpuid
	btl	$27, %ecx		/* OSXSAVE			*/
	jnc	.Lno_avx2
	btl	$28, %ecx		/* AVX				*/
	jnc	.Lno_avx2
	xorl	%ecx, %ecx
	xgetbv
	andl	$6, %eax		/* XMM(bit1) + YMM(bit2) state	*/
	cmpl	$6, %eax
	jne	.Lno_avx2
	xorl	%ecx, %ecx
	movl	$7, %eax
	cpuid
	btl	$5, %ebx		/* AVX2				*/
	jnc	.Lno_avx2
	movb	$1, .Lchip(%rip)
	movl	$1, %eax
	popq	%rbx
	movq	%r11, %rdx
	jmp	.Ldispatch

.Lno_avx2:
	movb	$2, .Lchip(%rip)
	movl	$2, %eax
	popq	%rbx
	movq	%r11, %rdx

.Ldispatch:
	cmpl	$1, %eax
	je	.Lavx2

	/* ============================================================ */
	/* SSE2 kernel                                                  */
	/* ============================================================ */
.Lsse2:
	unpcklpd	%xmm0, %xmm0		/* xmm0 = (a, a)	*/
	movq		%rdi, %rax		/* remaining count	*/
	movq		%rdx, %rcx		/* pointer		*/
	.p2align 4
.Lsse2_loop8:
	cmpq		$8, %rax
	jb		.Lsse2_tail
	movupd		(%rcx), %xmm1
	movupd		16(%rcx), %xmm2
	movupd		32(%rcx), %xmm3
	movupd		48(%rcx), %xmm4
	mulpd		%xmm0, %xmm1
	mulpd		%xmm0, %xmm2
	mulpd		%xmm0, %xmm3
	mulpd		%xmm0, %xmm4
	movupd		%xmm1, (%rcx)
	movupd		%xmm2, 16(%rcx)
	movupd		%xmm3, 32(%rcx)
	movupd		%xmm4, 48(%rcx)
	addq		$64, %rcx
	subq		$8, %rax
	jmp		.Lsse2_loop8

.Lsse2_tail:
	cmpq		$2, %rax
	jb		.Lsse2_scalar
	movupd		(%rcx), %xmm1
	mulpd		%xmm0, %xmm1
	movupd		%xmm1, (%rcx)
	addq		$16, %rcx
	subq		$2, %rax
.Lsse2_scalar:
	testq		%rax, %rax
	je		.Lsse2_done
	movsd		(%rcx), %xmm1
	mulsd		%xmm0, %xmm1
	movsd		%xmm1, (%rcx)
.Lsse2_done:
	ret

	/* ============================================================ */
	/* AVX2 kernel                                                  */
	/* ============================================================ */
	.p2align 4
.Lavx2:
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = (a,a,a,a)	*/
	movq		%rdi, %rax
	movq		%rdx, %rcx
	.p2align 4
.Lavx2_loop8:
	cmpq		$8, %rax
	jb		.Lavx2_tail
	vmovupd		(%rcx), %ymm1
	vmovupd		32(%rcx), %ymm2
	vmulpd		%ymm0, %ymm1, %ymm1
	vmulpd		%ymm0, %ymm2, %ymm2
	vmovupd		%ymm1, (%rcx)
	vmovupd		%ymm2, 32(%rcx)
	addq		$64, %rcx
	subq		$8, %rax
	jmp		.Lavx2_loop8

.Lavx2_tail:
	cmpq		$4, %rax
	jb		.Lavx2_2
	vmovupd		(%rcx), %ymm1
	vmulpd		%ymm0, %ymm1, %ymm1
	vmovupd		%ymm1, (%rcx)
	addq		$32, %rcx
	subq		$4, %rax
.Lavx2_2:
	cmpq		$2, %rax
	jb		.Lavx2_1
	vmovupd		(%rcx), %xmm1
	vmulpd		%xmm0, %xmm1, %xmm1
	vmovupd		%xmm1, (%rcx)
	addq		$16, %rcx
	subq		$2, %rax
.Lavx2_1:
	testq		%rax, %rax
	je		.Lavx2_done
	vmulsd		(%rcx), %xmm0, %xmm1
	vmovsd		%xmm1, (%rcx)
.Lavx2_done:
	vzeroupper
	ret

	.size	scal, .-scal

	.data
	.p2align 3
.Lchip:
	.zero	1			/* 0 = unchecked, 1 = AVX2, 2 = SSE2 */

	.section	.note.GNU-stack,"",@progbits
