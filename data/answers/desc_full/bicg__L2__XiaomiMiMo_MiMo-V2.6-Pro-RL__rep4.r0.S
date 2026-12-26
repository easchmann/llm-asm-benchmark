/*
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r);
 *
 *   A : n x m, row major  ( A[i][j] == A[i*m + j] )
 *   s : m elements  ->  s = A^T * r
 *   q : n elements  ->  q = A   * p
 *
 * System V AMD64 ABI, no external calls.
 * SSE2 (128-bit) is always used; AVX2 (256-bit) is used when the CPU and
 * the OS support it - probed at run time with CPUID + XGETBV so that the
 * code still runs on machines without AVX2.
 *
 * Register assignment inside the loops:
 *   rdi = m (constant)      rsi = n (row counter)
 *   rdx = A pointer (walks the rows contiguously)
 *   rcx = s pointer (walks one row)      r12 = s base
 *   rax = p base                         r11 = p pointer (walks one row)
 *   r8  = q pointer                      r9  = r pointer
 *   r10 = end of current row (then a counter)   rbx = loop threshold
 */

	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/*
	 * ---------------- feature probe ----------------
	 * CPUID writes EAX/EBX/ECX/EDX, so park A and s in r10/r11.
	 * r13d = 1  <=>  AVX2 usable.
	 */
	movq	%rdx, %r10		/* save A */
	movq	%rcx, %r11		/* save s */
	xorl	%r13d, %r13d

	movl	$1, %eax
	cpuid
	testl	$0x08000000, %ecx	/* OSXSAVE */
	je	.Lprobe_done
	testl	$0x10000000, %ecx	/* AVX     */
	je	.Lprobe_done
	xorl	%ecx, %ecx
	xgetbv
	andl	$6, %eax		/* XMM + YMM state enabled */
	cmpl	$6, %eax
	jne	.Lprobe_done
	xorl	%eax, %eax
	cpuid
	cmpl	$7, %eax
	jb	.Lprobe_done
	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$0x20, %ebx		/* AVX2 */
	je	.Lprobe_done
	movl	$1, %r13d
.Lprobe_done:

	/* ---------------- common setup ---------------- */
	movq	%r10, %rdx		/* rdx = A */
	movq	%r11, %rcx		/* rcx = s */
	movq	%rcx, %r12		/* r12 = s base */
	movq	%r9,  %rax		/* rax = p base */
	movq	32(%rsp), %r9		/* r9  = r */

	/*
	 * s is undefined on entry, so zero it first (m elements).
	 * Plain SSE2 is used here so that this code is shared by both paths.
	 */
	movq	%rcx, %r11
	movq	%rdi, %r10
	pxor	%xmm0, %xmm0
	shrq	$1, %r10		/* number of 2-element blocks */
	je	.Lzero_tail
.Lzero_loop:
	movupd	%xmm0, (%r11)
	addq	$16, %r11
	decq	%r10
	jne	.Lzero_loop
.Lzero_tail:
	testb	$1, %dil
	je	.Lzero_done
	movq	$0, (%r11)
.Lzero_done:

	testl	%r13d, %r13d
	je	.Lsse2

	/* =================================================================
	 *                        AVX2 / 256-bit path
	 * ================================================================= */

.Lrow_a:
	movq	%r12, %rcx		/* s walk for this row */
	movq	%rax, %r11		/* p walk for this row */
	vbroadcastsd (%r9), %ymm7	/* {r[i],r[i],r[i],r[i]} */
	vmovsd	(%r9), %xmm8		/* r[i]                  */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%xmm15, %xmm15, %xmm15	/* scalar head accumulator */

	/* scalar head: first (m & 3) elements */
	movq	%rdi, %r10
	andq	$3, %r10
	je	.Lhead_a_done
.Lhead_a:
	vmovsd	(%rdx), %xmm4		/* Aij */
	vmovsd	(%r11), %xmm5		/* pj  */
	vmulsd	%xmm4, %xmm5, %xmm5	/* Aij*pj */
	vaddsd	%xmm5, %xmm15, %xmm15
	vmulsd	%xmm8, %xmm4, %xmm4	/* Aij*ri */
	vaddsd	(%rcx), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	addq	$8, %r11
	decq	%r10
	jne	.Lhead_a
.Lhead_a_done:
	movq	%rdi, %r10
	andq	$-4, %r10
	leaq	(%rdx, %r10, 8), %r10	/* end of (row / row of s) */
	leaq	-128(%r10), %rbx	/* >= 16 elements left? */
	cmpq	%rbx, %rdx
	ja	.Lvec4_a

	.p2align 4
.Lvec16_a:
	/* --- 4 elements, accumulator 0 --- */
	vmovupd	(%rdx), %ymm4
	vmovupd	(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	(%rcx), %ymm6
	vmulpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx)

	/* --- 4 elements, accumulator 1 --- */
	vmovupd	32(%rdx), %ymm4
	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	32(%rcx), %ymm6
	vmulpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rcx)

	/* --- 4 elements, accumulator 2 --- */
	vmovupd	64(%rdx), %ymm4
	vmovupd	64(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	64(%rcx), %ymm6
	vmulpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, 64(%rcx)

	/* --- 4 elements, accumulator 3 --- */
	vmovupd	96(%rdx), %ymm4
	vmovupd	96(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmovupd	96(%rcx), %ymm6
	vmulpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, 96(%rcx)

	addq	$128, %rdx
	addq	$128, %rcx
	addq	$128, %r11
	cmpq	%rbx, %rdx
	jbe	.Lvec16_a

	.p2align 4
.Lvec4_a:
	cmpq	%r10, %rdx
	jae	.Lrow_end_a
	vmovupd	(%rdx), %ymm4
	vmovupd	(%r11), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	(%rcx), %ymm6
	vmulpd	%ymm7, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	addq	$32, %r11
	jmp	.Lvec4_a

.Lrow_end_a:
	/* horizontal sum of the accumulators -> q[i] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$1, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	addq	$8, %r8			/* next q[i] */
	addq	$8, %r9			/* next r[i] */
	decq	%rsi
	jne	.Lrow_a

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	/* =================================================================
	 *                        SSE2 / 128-bit path
	 * ================================================================= */

.Lsse2:
.Lrow_s:
	movq	%r12, %rcx
	movq	%rax, %r11
	movsd	(%r9), %xmm8
	unpcklpd %xmm8, %xmm8		/* {r[i], r[i]} */
	xorpd	%xmm0, %xmm0		/* accumulator 0 */
	xorpd	%xmm1, %xmm1		/* accumulator 1 */
	xorpd	%xmm15, %xmm15		/* head accumulator */

	/* scalar head: first (m & 1) element */
	movq	%rdi, %r10
	andq	$1, %r10
	je	.Lhead_s_done
.Lhead_s:
	movsd	(%rdx), %xmm4
	movsd	(%r11), %xmm5
	mulsd	%xmm4, %xmm5		/* Aij*pj */
	addsd	%xmm5, %xmm15
	mulsd	%xmm8, %xmm4		/* Aij*ri */
	addsd	(%rcx), %xmm4
	movsd	%xmm4, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	addq	$8, %r11
	decq	%r10
	jne	.Lhead_s
.Lhead_s_done:
	movq	%rdi, %r10
	andq	$-2, %r10
	leaq	(%rdx, %r10, 8), %r10	/* end of row */
	leaq	-32(%r10), %rbx		/* >= 4 elements left? */
	cmpq	%rbx, %rdx
	ja	.Lvec2_s

	.p2align 4
.Lvec4_s:
	/* --- 2 elements, accumulator 0 --- */
	movupd	(%rdx), %xmm4
	movupd	(%r11), %xmm5
	mulpd	%xmm4, %xmm5
	addpd	%xmm5, %xmm0
	mulpd	%xmm8, %xmm4
	addpd	(%rcx), %xmm4
	movupd	%xmm4, (%rcx)

	/* --- 2 elements, accumulator 1 --- */
	movupd	16(%rdx), %xmm6
	movupd	16(%r11), %xmm5
	mulpd	%xmm6, %xmm5
	addpd	%xmm5, %xmm1
	mulpd	%xmm8, %xmm6
	addpd	16(%rcx), %xmm6
	movupd	%xmm6, 16(%rcx)

	addq	$32, %rdx
	addq	$32, %rcx
	addq	$32, %r11
	cmpq	%rbx, %rdx
	jbe	.Lvec4_s

	.p2align 4
.Lvec2_s:
	cmpq	%r10, %rdx
	jae	.Lrow_end_s
	movupd	(%rdx), %xmm4
	movupd	(%r11), %xmm5
	mulpd	%xmm4, %xmm5
	addpd	%xmm5, %xmm0
	mulpd	%xmm8, %xmm4
	addpd	(%rcx), %xmm4
	movupd	%xmm4, (%rcx)
	addq	$16, %rdx
	addq	$16, %rcx
	addq	$16, %r11
	jmp	.Lvec2_s

.Lrow_end_s:
	addpd	%xmm1, %xmm0
	movapd	%xmm0, %xmm1
	unpckhpd %xmm1, %xmm1
	addsd	%xmm1, %xmm0
	addsd	%xmm15, %xmm0
	movsd	%xmm0, (%r8)

	addq	$8, %r8
	addq	$8, %r9
	decq	%rsi
	jne	.Lrow_s

	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
