	.file	"axpy.S"
	.text

/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 *   y[i] = a * x[i] + y[i]   for i = 0 .. n-1      (n >= 1, x and y disjoint)
 *
 * System V AMD64 ABI inputs:
 *   %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
 *
 * The kernel uses AVX2 (4 packed doubles per vector) when the CPU and the OS
 * support AVX/YMM state, and falls back to SSE2 otherwise.  Every element is
 * computed as (a*x) + y with separate multiply and add (no FMA), so the
 * rounding is exactly the same as the scalar reference.
 */

	.globl	axpy
	.type	axpy, @function
	.p2align 4
axpy:
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do if n <= 0 */

	/*
	 * Detect AVX2 (and OS support for the YMM register state).
	 * CPUID/XGETBV clobber %rax/%rbx/%rcx/%rdx; %rdx holds y, so save it.
	 */
	pushq	%rbx
	pushq	%rdx			/* save y */
	movl	$1, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$0x08000000, %ecx	/* ECX.27: OSXSAVE */
	jz	.Lsse2
	testl	$0x10000000, %ecx	/* ECX.28: AVX      */
	jz	.Lsse2
	xorl	%ecx, %ecx
	xgetbv				/* EAX = XCR0 */
	andl	$6, %eax		/* require XMM(bit1) + YMM(bit2) state */
	cmpl	$6, %eax
	jne	.Lsse2
	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$0x20, %ebx		/* EBX.5: AVX2 */
	jz	.Lsse2

	popq	%rdx			/* restore y */
	popq	%rbx
	jmp	.Lavx2

	/* ---------------------------------------------------------
	 * SSE2 kernel: 2 doubles per vector, scalar tail
	 * ------------------------------------------------------- */
.Lsse2:
	popq	%rdx			/* restore y */
	popq	%rbx

	unpcklpd %xmm0, %xmm0		/* %xmm0 = [a, a] */
	movq	%rdi, %rcx		/* %rcx = elements still to do */
	cmpq	$2, %rdi
	jb	.Lsse2_scalar
	movq	%rdi, %r8
	shrq	$1, %r8			/* 2 elements per pass */
	andq	$1, %rcx		/* 0 or 1 element left over */
	.p2align 4
.Lsse2_loop:
	movupd	(%rsi), %xmm1		/* x[i],x[i+1] */
	movupd	(%rdx), %xmm2		/* y[i],y[i+1] */
	mulpd	%xmm0, %xmm1		/* a*x */
	addpd	%xmm2, %xmm1		/* a*x + y */
	movupd	%xmm1, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx
	decq	%r8
	jnz	.Lsse2_loop

.Lsse2_scalar:
	testq	%rcx, %rcx
	jz	.Lsse2_done
.Lsse2_scalar_loop:
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rdx), %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lsse2_scalar_loop
.Lsse2_done:
	ret

	/* ---------------------------------------------------------
	 * AVX2 kernel: 4 doubles per vector, 8 doubles per pass, tail
	 * ------------------------------------------------------- */
	.p2align 4
.Lavx2:
	vbroadcastsd	%xmm0, %ymm0		/* %ymm0 = a,a,a,a */
	movq	%rdi, %rcx		/* %rcx = elements still to do */
	cmpq	$8, %rdi
	jb	.Lavx2_4
	movq	%rdi, %r8
	shrq	$3, %r8			/* 8 elements per pass */
	andq	$7, %rcx		/* 0..7 elements left over */
	.p2align 4
.Lavx2_8:
	vmovupd	(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmovupd	(%rdx), %ymm3
	vmovupd	32(%rdx), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm1, (%rdx)
	vmovupd	%ymm2, 32(%rdx)
	addq	$64, %rsi
	addq	$64, %rdx
	decq	%r8
	jnz	.Lavx2_8

.Lavx2_4:
	cmpq	$4, %rcx
	jb	.Lavx2_scalar
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx

.Lavx2_scalar:
	testq	%rcx, %rcx
	jz	.Lavx2_done
.Lavx2_scalar_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lavx2_scalar_loop
.Lavx2_done:
	vzeroupper
	ret

.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
