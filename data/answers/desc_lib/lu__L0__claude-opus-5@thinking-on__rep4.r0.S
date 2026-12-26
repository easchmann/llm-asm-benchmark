/* LU decomposition with partial pivoting (row-major)
 *   long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv, returns info in rax
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only (no FMA,
 * so the arithmetic is bit-identical to the scalar reference).
 */

	.section .rodata
	.align 16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
	.globl	lu
	.type	lu, @function
lu:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	xor	%eax, %eax		/* info = 0            */
	mov	%rdi, %r8
	shl	$3, %r8			/* ldb = n*8 bytes     */
	xor	%ebx, %ebx		/* k = 0               */
	vmovapd	.LCabs(%rip), %xmm7	/* |x| mask            */
	mov	%rsi, %r12		/* r12 = &A[k*n+0]     */

/* ---------------- main loop over k ---------------- */
.Lkloop:
	cmp	%rdi, %rbx
	jge	.Ldone
	lea	(%r12,%rbx,8), %r13	/* r13 = &A[k*n+k]     */

/* ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| ---- */
	mov	%rbx, %r10		/* p = k               */
	vmovsd	(%r13), %xmm0
	vandpd	%xmm7, %xmm0, %xmm0	/* best = |A[k*n+k]|   */
	mov	%rbx, %r11		/* i = k               */
	mov	%r13, %r14		/* ptr = &A[i*n+k]     */
.Lpiv:
	inc	%r11
	cmp	%rdi, %r11
	jge	.Lpivdone
	add	%r8, %r14
	vmovsd	(%r14), %xmm1
	vandpd	%xmm7, %xmm1, %xmm1
	vcomisd	%xmm0, %xmm1		/* flags for |A[i,k]| ? best */
	jbe	.Lpiv			/* NaN/<=  -> keep best      */
	vmovapd	%xmm1, %xmm0
	mov	%r11, %r10
	jmp	.Lpiv
.Lpivdone:
	mov	%r10, (%rdx,%rbx,8)	/* ipiv[k] = p         */

/* ---- row p base pointer, test A[p*n+k] != 0.0 ---- */
	mov	%r10, %r14
	imul	%r8, %r14
	add	%rsi, %r14		/* r14 = &A[p*n+0]     */
	mov	(%r14,%rbx,8), %r15	/* raw bits            */
	add	%r15, %r15		/* drop sign bit       */
	jz	.Lzero			/* +-0.0 -> singular   */

	cmp	%rbx, %r10
	je	.Lnoswap

/* ---- swap rows k and p (full length n) ---- */
	mov	%rdi, %rcx
	mov	%r12, %r15
	mov	%r14, %r11
.Lsw4:
	cmp	$4, %rcx
	jl	.Lsw1
	vmovupd	(%r15), %ymm1
	vmovupd	(%r11), %ymm2
	vmovupd	%ymm2, (%r15)
	vmovupd	%ymm1, (%r11)
	add	$32, %r15
	add	$32, %r11
	sub	$4, %rcx
	jmp	.Lsw4
.Lsw1:
	test	%rcx, %rcx
	jz	.Lnoswap
.Lsw1l:
	vmovsd	(%r15), %xmm1
	vmovsd	(%r11), %xmm2
	vmovsd	%xmm2, (%r15)
	vmovsd	%xmm1, (%r11)
	add	$8, %r15
	add	$8, %r11
	dec	%rcx
	jnz	.Lsw1l

.Lnoswap:
/* ---- scale column below diagonal ---- */
	vmovsd	(%r13), %xmm0		/* pivot = A[k*n+k]    */
	mov	%r13, %r14
	mov	%rbx, %r11
.Lscale:
	inc	%r11
	cmp	%rdi, %r11
	jge	.Lupdate
	add	%r8, %r14
	vmovsd	(%r14), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14)
	jmp	.Lscale

.Lzero:
	test	%rax, %rax
	jnz	.Lupdate
	lea	1(%rbx), %rax		/* info = k+1          */

/* ---- rank-1 update of trailing submatrix ---- */
.Lupdate:
	mov	%rdi, %r9
	sub	%rbx, %r9
	dec	%r9			/* m = n-k-1           */
	jle	.Lnextk
	lea	1(%rbx), %r11		/* i = k+1             */
	lea	(%r12,%r8), %r14	/* &A[i*n+0]           */
.Liloop:
	vbroadcastsd (%r14,%rbx,8), %ymm0	/* mult = A[i*n+k]  */
	lea	8(%r13), %r15		/* &A[k*n+k+1]         */
	lea	8(%r14,%rbx,8), %rcx	/* &A[i*n+k+1]         */
	mov	%r9, %r10		/* remaining j count   */
.Lj8:
	cmp	$8, %r10
	jl	.Lj4
	vmovupd	(%r15), %ymm1
	vmovupd	32(%r15), %ymm3
	vmovupd	(%rcx), %ymm2
	vmovupd	32(%rcx), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm3, %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm2, (%rcx)
	vmovupd	%ymm4, 32(%rcx)
	add	$64, %r15
	add	$64, %rcx
	sub	$8, %r10
	jmp	.Lj8
.Lj4:
	cmp	$4, %r10
	jl	.Lj1
	vmovupd	(%r15), %ymm1
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)
	add	$32, %r15
	add	$32, %rcx
	sub	$4, %r10
.Lj1:
	test	%r10, %r10
	jz	.Ljdone
.Lj1l:
	vmovsd	(%r15), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	add	$8, %r15
	add	$8, %rcx
	dec	%r10
	jnz	.Lj1l
.Ljdone:
	add	%r8, %r14
	inc	%r11
	cmp	%rdi, %r11
	jl	.Liloop

.Lnextk:
	add	%r8, %r12		/* advance row-k base  */
	inc	%rbx
	jmp	.Lkloop

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
