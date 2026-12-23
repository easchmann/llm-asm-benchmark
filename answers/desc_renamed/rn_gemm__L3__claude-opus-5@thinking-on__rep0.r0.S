/* call-id: 437264
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *   P = t*P + s*U*V      (all column-major, ld == row count)
 *
 * rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t,
 * r8  = cols, r9 = inner
 */
	.text
	.globl	blend_product
	.type	blend_product, @function
blend_product:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$16, %rsp

	vmovsd	%xmm0, (%rsp)		/* s */
	vmovsd	%xmm1, 8(%rsp)		/* t */

	test	%rcx, %rcx		/* rows <= 0 ? */
	jle	.Lret
	test	%r8, %r8		/* cols <= 0 ? */
	jle	.Lret

/* ---------------- phase 1: P *= t  over rows*cols elements ------------- */
	mov	%rcx, %rax
	imul	%r8, %rax		/* n = rows*cols */
	mov	%rdi, %r11
	vbroadcastsd 8(%rsp), %ymm3	/* t broadcast */

	sub	$16, %rax
	jb	.Lsc_tail
.Lsc16:
	vmulpd	(%r11), %ymm3, %ymm0
	vmulpd	32(%r11), %ymm3, %ymm1
	vmulpd	64(%r11), %ymm3, %ymm2
	vmulpd	96(%r11), %ymm3, %ymm4
	vmovupd	%ymm0, (%r11)
	vmovupd	%ymm1, 32(%r11)
	vmovupd	%ymm2, 64(%r11)
	vmovupd	%ymm4, 96(%r11)
	add	$128, %r11
	sub	$16, %rax
	jae	.Lsc16
.Lsc_tail:
	add	$16, %rax
.Lsc4:
	cmp	$4, %rax
	jb	.Lsc1
	vmulpd	(%r11), %ymm3, %ymm0
	vmovupd	%ymm0, (%r11)
	add	$32, %r11
	sub	$4, %rax
	jmp	.Lsc4
.Lsc1:
	test	%rax, %rax
	jz	.Lgemm
.Lsc1l:
	vmulsd	(%r11), %xmm3, %xmm0
	vmovsd	%xmm0, (%r11)
	add	$8, %r11
	dec	%rax
	jnz	.Lsc1l

/* ---------------- phase 2: P += s * U * V ------------------------------ */
.Lgemm:
	test	%r9, %r9		/* inner <= 0 -> nothing to add */
	jle	.Lret

	mov	%rcx, %r12
	shl	$3, %r12		/* ldu = ldp = rows*8 bytes */
	mov	%r9, %r13
	shl	$3, %r13		/* ldv = inner*8 bytes */
	lea	(%r13,%r13,2), %rbp	/* 3*ldv */
	mov	%r8, %rax		/* remaining columns */

/* ===== blocks of 4 columns ===== */
.Lj4loop:
	cmp	$4, %rax
	jl	.Lj1check

	mov	%rcx, %r8		/* remaining rows */
	mov	%rdi, %r14		/* P(i, j)   */
	mov	%rsi, %r15		/* U(i, 0)   */

.Li4:
	cmp	$4, %r8
	jl	.Li1
	/* ---- 4x4 kernel ---- */
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	mov	%r15, %r11		/* U(i,k) */
	mov	%rdx, %rbx		/* V(k,j) */
	mov	%r9, %r10		/* k count */
.Lk44:
	vmovupd	(%r11), %ymm0
	vbroadcastsd (%rbx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vbroadcastsd (%rbx,%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vbroadcastsd (%rbx,%r13,2), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vbroadcastsd (%rbx,%rbp), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	add	%r12, %r11
	add	$8, %rbx
	dec	%r10
	jnz	.Lk44

	vbroadcastsd (%rsp), %ymm1	/* s */
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vmulpd	%ymm1, %ymm6, %ymm6
	vmulpd	%ymm1, %ymm7, %ymm7
	lea	(%r14,%r12,2), %r10
	vaddpd	(%r14), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14)
	vaddpd	(%r14,%r12), %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%r12)
	vaddpd	(%r10), %ymm6, %ymm6
	vmovupd	%ymm6, (%r10)
	vaddpd	(%r10,%r12), %ymm7, %ymm7
	vmovupd	%ymm7, (%r10,%r12)

	add	$32, %r14
	add	$32, %r15
	sub	$4, %r8
	jmp	.Li4

.Li1:
	test	%r8, %r8
	jz	.Lj4next
.Li1loop:
	/* ---- 1x4 kernel ---- */
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	mov	%r15, %r11
	mov	%rdx, %rbx
	mov	%r9, %r10
.Lk14:
	vmovsd	(%r11), %xmm0
	vmovsd	(%rbx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%rbx,%r13), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%rbx,%r13,2), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vmovsd	(%rbx,%rbp), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7
	add	%r12, %r11
	add	$8, %rbx
	dec	%r10
	jnz	.Lk14

	vmovsd	(%rsp), %xmm1
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm5, %xmm5
	vmulsd	%xmm1, %xmm6, %xmm6
	vmulsd	%xmm1, %xmm7, %xmm7
	lea	(%r14,%r12,2), %r10
	vaddsd	(%r14), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14)
	vaddsd	(%r14,%r12), %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%r12)
	vaddsd	(%r10), %xmm6, %xmm6
	vmovsd	%xmm6, (%r10)
	vaddsd	(%r10,%r12), %xmm7, %xmm7
	vmovsd	%xmm7, (%r10,%r12)

	add	$8, %r14
	add	$8, %r15
	dec	%r8
	jnz	.Li1loop

.Lj4next:
	lea	(%rdi,%r12,4), %rdi	/* P += 4*ldp */
	lea	(%rdx,%r13,4), %rdx	/* V += 4*ldv */
	sub	$4, %rax
	jmp	.Lj4loop

/* ===== leftover columns, one at a time ===== */
.Lj1check:
	test	%rax, %rax
	jle	.Lret
.Lj1:
	mov	%rcx, %r8
	mov	%rdi, %r14
	mov	%rsi, %r15
.Lc4:
	cmp	$4, %r8
	jl	.Lc1
	vxorpd	%ymm4, %ymm4, %ymm4
	mov	%r15, %r11
	mov	%rdx, %rbx
	mov	%r9, %r10
.Lk41:
	vmovupd	(%r11), %ymm0
	vbroadcastsd (%rbx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	add	%r12, %r11
	add	$8, %rbx
	dec	%r10
	jnz	.Lk41
	vbroadcastsd (%rsp), %ymm1
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	(%r14), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14)
	add	$32, %r14
	add	$32, %r15
	sub	$4, %r8
	jmp	.Lc4
.Lc1:
	test	%r8, %r8
	jz	.Lj1next
.Lc1loop:
	vxorpd	%xmm4, %xmm4, %xmm4
	mov	%r15, %r11
	mov	%rdx, %rbx
	mov	%r9, %r10
.Lk11:
	vmovsd	(%r11), %xmm0
	vmulsd	(%rbx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	add	%r12, %r11
	add	$8, %rbx
	dec	%r10
	jnz	.Lk11
	vmulsd	(%rsp), %xmm4, %xmm4
	vaddsd	(%r14), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14)
	add	$8, %r14
	add	$8, %r15
	dec	%r8
	jnz	.Lc1loop
.Lj1next:
	add	%r12, %rdi
	add	%r13, %rdx
	dec	%rax
	jnz	.Lj1

.Lret:
	vzeroupper
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	blend_product, .-blend_product

	.section	.note.GNU-stack,"",@progbits
