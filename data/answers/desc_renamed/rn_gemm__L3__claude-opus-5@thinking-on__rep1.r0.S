/* blend_product: P = t*P + s*(U*V), column-major
 *   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows,
 *   xmm1 = t, r8 = cols, r9 = inner
 *
 * U: rows x inner, V: inner x cols, P: rows x cols (all column-major)
 * P(i,j) = t*P(i,j) + s * sum_k U(i,k)*V(k,j)
 *
 * Register usage inside the loops:
 *   rsi = U base          r10 = P column-block base
 *   rdx = V column-block  r15 = U + i*8 (row-block base)
 *   rcx = rows            rax = P + i*8 + colblk (row-block ptr)
 *   r8  = cols remaining  rdi = rows remaining
 *   r9  = inner           r11 = k counter / scratch store ptr
 *   r12 = rows*8          rbx = U k-walker
 *   r13 = inner*8         rbp = V k-walker
 *   r14 = 3*inner*8
 *   ymm15 = s broadcast   ymm14 = t broadcast
 */
	.text
	.globl	blend_product
	.type	blend_product, @function
blend_product:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm15		/* s in all lanes */
	vbroadcastsd	%xmm1, %ymm14		/* t in all lanes */

	movq	%rcx, %r12
	shlq	$3, %r12			/* rows*8  */
	movq	%r9, %r13
	shlq	$3, %r13			/* inner*8 */
	leaq	(%r13,%r13,2), %r14		/* 3*inner*8 */
	movq	%rdi, %r10			/* P column-block base */

/* ======================= blocks of 4 columns ======================= */
.L4c:
	cmpq	$4, %r8
	jl	.L1c_pre

	movq	%r10, %rax			/* P row ptr   */
	movq	%rsi, %r15			/* U row ptr   */
	movq	%rcx, %rdi			/* rows left   */
	cmpq	$4, %rdi
	jl	.L4c1r_pre

/* ---- 4 columns x 4 rows ---- */
.L4c4r:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	%r15, %rbx
	movq	%rdx, %rbp
	movq	%r9, %r11
.L4c4r_k:
	vmovupd	(%rbx), %ymm4			/* U(i..i+3, k) */
	vbroadcastsd	(%rbp), %ymm5		/* V(k, j+0) */
	vbroadcastsd	(%rbp,%r13,1), %ymm6	/* V(k, j+1) */
	vbroadcastsd	(%rbp,%r13,2), %ymm7	/* V(k, j+2) */
	vbroadcastsd	(%rbp,%r14,1), %ymm8	/* V(k, j+3) */
	vmulpd	%ymm4, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	%r12, %rbx
	addq	$8, %rbp
	decq	%r11
	jnz	.L4c4r_k

	movq	%rax, %r11
	vmovupd	(%r11), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11)
	addq	%r12, %r11
	vmovupd	(%r11), %ymm5
	vmulpd	%ymm14, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11)
	addq	%r12, %r11
	vmovupd	(%r11), %ymm6
	vmulpd	%ymm14, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11)
	addq	%r12, %r11
	vmovupd	(%r11), %ymm7
	vmulpd	%ymm14, %ymm7, %ymm7
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm7, %ymm7
	vmovupd	%ymm7, (%r11)

	addq	$32, %rax
	addq	$32, %r15
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.L4c4r

/* ---- 4 columns x 1 row (row remainder) ---- */
.L4c1r_pre:
	testq	%rdi, %rdi
	jz	.L4c_next
.L4c1r:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	movq	%r15, %rbx
	movq	%rdx, %rbp
	movq	%r9, %r11
.L4c1r_k:
	vmovsd	(%rbx), %xmm4
	vmovsd	(%rbp), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	(%rbp,%r13,1), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm1, %xmm1
	vmovsd	(%rbp,%r13,2), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2
	vmovsd	(%rbp,%r14,1), %xmm8
	vmulsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm3, %xmm3
	addq	%r12, %rbx
	addq	$8, %rbp
	decq	%r11
	jnz	.L4c1r_k

	movq	%rax, %r11
	vmovsd	(%r11), %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11)
	addq	%r12, %r11
	vmovsd	(%r11), %xmm5
	vmulsd	%xmm14, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11)
	addq	%r12, %r11
	vmovsd	(%r11), %xmm6
	vmulsd	%xmm14, %xmm6, %xmm6
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11)
	addq	%r12, %r11
	vmovsd	(%r11), %xmm7
	vmulsd	%xmm14, %xmm7, %xmm7
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7
	vmovsd	%xmm7, (%r11)

	addq	$8, %rax
	addq	$8, %r15
	decq	%rdi
	jnz	.L4c1r

.L4c_next:
	leaq	(%r10,%r12,4), %r10		/* P += 4*rows  */
	leaq	(%rdx,%r13,4), %rdx		/* V += 4*inner */
	subq	$4, %r8
	jmp	.L4c

/* ======================= single columns (tail) ===================== */
.L1c_pre:
	testq	%r8, %r8
	jz	.Ldone
.L1c:
	movq	%r10, %rax
	movq	%rsi, %r15
	movq	%rcx, %rdi
	cmpq	$4, %rdi
	jl	.L1c1r_pre

/* ---- 1 column x 4 rows ---- */
.L1c4r:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r15, %rbx
	movq	%rdx, %rbp
	movq	%r9, %r11
.L1c4r_k:
	vmovupd	(%rbx), %ymm4
	vbroadcastsd	(%rbp), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r12, %rbx
	addq	$8, %rbp
	decq	%r11
	jnz	.L1c4r_k

	vmovupd	(%rax), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rax)

	addq	$32, %rax
	addq	$32, %r15
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.L1c4r

/* ---- 1 column x 1 row ---- */
.L1c1r_pre:
	testq	%rdi, %rdi
	jz	.L1c_next
.L1c1r:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r15, %rbx
	movq	%rdx, %rbp
	movq	%r9, %r11
.L1c1r_k:
	vmovsd	(%rbx), %xmm4
	vmovsd	(%rbp), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	%r12, %rbx
	addq	$8, %rbp
	decq	%r11
	jnz	.L1c1r_k

	vmovsd	(%rax), %xmm4
	vmulsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	addq	$8, %rax
	addq	$8, %r15
	decq	%rdi
	jnz	.L1c1r

.L1c_next:
	addq	%r12, %r10			/* P += rows  */
	addq	%r13, %rdx			/* V += inner */
	decq	%r8
	jnz	.L1c

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	blend_product, .-blend_product
	.section	.note.GNU-stack,"",@progbits
