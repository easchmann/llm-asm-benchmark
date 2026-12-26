/* jacobi1d(tsteps, n, A, B): x86-64 AVX implementation, AT&T syntax */

	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	/* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B                     */
	/* One sweep = 2 half-steps; each half-step reads *src and writes   */
	/* *dst, then the two pointers are swapped.  After an even number   */
	/* of half-steps %rdx/%rcx are A/B again.                            */
	add	%rdi, %rdi		/* %rdi = 2 * tsteps = #half-steps */

	mov	%rsi, %r9
	dec	%r9			/* %r9 = n - 1 (exclusive end of interior) */

	mov	%rsi, %r8
	sub	$2, %r8			/* %r8 = n - 2                       */
	and	$-4, %r8		/* (n-2) & -4                       */
	inc	%r8			/* %r8 = 1 + ((n-2) & -4) = vector end */

	vbroadcastsd	.Lthree(%rip), %ymm2	/* 3.0 in 4 lanes, low lane = 3.0 */

	.p2align 4
.Lhalf:
	mov	$1, %rax		/* i = 1                             */
	cmp	%r8, %rax
	jge	.Lscalar		/* fewer than 4 interior elements    */

	.p2align 4
.Lvec:					/* dst[i..i+3] = (src[i-1..i+2]      */
					/*              + src[i..i+3]        */
					/*              + src[i+1..i+4]) / 3 */
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	cmp	%r8, %rax
	jl	.Lvec

	.p2align 4
.Lscalar:				/* tail: one element at a time       */
	cmp	%r9, %rax		/* while i < n-1                     */
	jge	.Lnext
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0	/* / 3.0 (low lane of %ymm2)         */
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lscalar

.Lnext:
	xchg	%rdx, %rcx		/* swap source and destination       */
	dec	%rdi
	jnz	.Lhalf

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align 3
.Lthree:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
