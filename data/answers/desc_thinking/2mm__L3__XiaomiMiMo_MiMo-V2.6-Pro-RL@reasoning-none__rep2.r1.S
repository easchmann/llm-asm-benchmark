	.globl mm2
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp			/* 16-byte align: 7 pushes+ret=56, +8 = 64 */

	/* Save all arguments to stack below rbp for reliable access */
	subq	$80, %rsp			/* alloc space for saved args (offsets below) */
	movq	%rdi, -56(%rbp)			/* ni */
	movq	%rsi, -64(%rbp)			/* nj */
	movq	%rdx, -72(%rbp)			/* nk */
	movq	%rcx, -80(%rbp)			/* nl */
	movq	%r8,  -88(%rbp)			/* tmp */
	movq	%r9,  -96(%rbp)			/* A */
	/* B, C, D are on the incoming stack at 16(%rbp), 24(%rbp), 32(%rbp) */

	/* Useful vector constants */
	vbroadcastsd %xmm0, %ymm8		/* ymm8 = alpha broadcast */
	vbroadcastsd %xmm1, %ymm9		/* ymm9 = beta broadcast */

	/* ------------- Pass 1: D = beta * D ------------- */
	movq	-56(%rbp), %r12			/* r12 = i (ni) */
	movq	32(%rbp), %rbx			/* rbx = D row ptr */
	movq	-80(%rbp), %r13			/* r13 = nl */
	movq	%r13, %rax
	shlq	$3, %rax			/* rax = nl*8 (row stride) */

.Lscale_row:
	movq	%r13, %rcx			/* rcx = count = nl */
	movq	%rbx, %rdx			/* rdx = cur ptr */
.Lscale_vec:
	cmpq	$4, %rcx
	jl	.Lscale_tail
	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm0, %ymm9, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lscale_vec
.Lscale_tail:
	testq	%rcx, %rcx
	jz	.Lscale_done
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jmp	.Lscale_tail
.Lscale_done:
	addq	%rax, %rbx
	decq	%r12
	jnz	.Lscale_row

	/* ------------- Pass 2: tmp = alpha * (A * B) ------------- */
	/*
	 * tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
	 * Loop i over rows of A (contiguous in k) and rows of tmp (contiguous in j).
	 * For fixed i: zero tmp row, then for each k: a = alpha*A[i][k], broadcast,
	 *   tmp_row += a * B_row_k
	 */
	movq	-56(%rbp), %r12			/* i counter */
	movq	-96(%rbp), %rbx			/* A ptr current row (i) */
	movq	-88(%rbp), %r13			/* tmp ptr current row (i) */
	movq	16(%rbp), %r14			/* B ptr base (used as B row for k=0 initially) */
	movq	-64(%rbp), %r15			/* r15 = nj */
	movq	-72(%rbp), %r8			/* r8  = nk */
	movq	%r15, %r9
	shlq	$3, %r9				/* r9  = nj*8 = row stride of B and tmp */
	movq	%r8, %r10
	shlq	$3, %r10			/* r10 = nk*8 = row stride of A */

.Lab_row:
	/* Zero tmp row (length nj) at r13 */
	vpxor	%xmm0, %xmm0, %xmm0
	movq	%r15, %rcx
	movq	%r13, %rdx
.Lzero_vec:
	cmpq	$4, %rcx
	jl	.Lzero_tail
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lzero_vec
.Lzero_tail:
	testq	%rcx, %rcx
	jz	.Lzero_done
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jmp	.Lzero_tail
.Lzero_done:

	/* Inner k loop */
	movq	%rbx, %rdi			/* rdi = A ptr at A[i,0] */
	movq	%r14, %rsi			/* rsi = B ptr at B[0,0] */
	movq	%r8,  %r11			/* k counter */
.Lab_k:
	/* load a = alpha * A[i,k] */
	vmovsd	(%rdi), %xmm2
	vmulsd	%xmm2, %xmm8, %xmm2		/* xmm2 = alpha * A[i,k] */
	vbroadcastsd %xmm2, %ymm2

	movq	%r13, %rdx			/* tmp row ptr */
	movq	%rsi, %rcx			/* B row ptr */
	movq	%r15, %rax			/* j counter */
.Lab_j_vec:
	cmpq	$4, %rax
	jl	.Lab_j_tail
	vmovupd	(%rcx), %ymm0
	vmulpd	%ymm0, %ymm2, %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lab_j_vec
.Lab_j_tail:
	testq	%rax, %rax
	jz	.Lab_j_done
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm0, %xmm2, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jmp	.Lab_j_tail
.Lab_j_done:

	addq	$8, %rdi			/* next k in A */
	addq	%r9, %rsi			/* next row of B */
	decq	%r11
	jnz	.Lab_k

	/* advance row pointers */
	addq	%r10, %rbx			/* A -> next row */
	addq	%r9,  %r13			/* tmp -> next row */
	/* B stays at B[0,0]; reuse r14 as base */
	decq	%r12
	jnz	.Lab_row

	/* ------------- Pass 3: D += tmp * C ------------- */
	/*
	 * D[i][l] += sum_j tmp[i][j] * C[j][l]
	 * Loop i over tmp rows and D rows, j over tmp cols and C rows,
	 * l contiguous over C/D cols.
	 */
	movq	-56(%rbp), %r12			/* i counter */
	movq	-88(%rbp), %r13			/* tmp ptr (row i) */
	movq	32(%rbp), %r14			/* D ptr (row i) */
	movq	24(%rbp), %r15			/* C base (row 0) */
	movq	-64(%rbp), %rbx			/* nj */
	movq	-80(%rbp), %rcx			/* nl */
	movq	%rcx, %r8
	shlq	$3, %r8				/* r8 = nl*8 = row stride of C and D */
	movq	%rbx, %r9
	shlq	$3, %r9				/* r9 = nj*8 = row stride of tmp */

.Lab2_row:
	movq	%r15, %rsi			/* C ptr at C[0,0] */
	movq	%r13, %rdi			/* tmp ptr */
	movq	%rbx, %r11			/* j counter */
.Lab2_j:
	vmovsd	(%rdi), %xmm2
	vbroadcastsd %xmm2, %ymm2
	movq	%r14, %rdx			/* D ptr at D[i,0] */
	movq	%rsi, %r10			/* C ptr at C[j,0] */
	movq	%rcx, %rax			/* l counter */
.Lab2_l_vec:
	cmpq	$4, %rax
	jl	.Lab2_l_tail
	vmovupd	(%r10), %ymm0
	vmulpd	%ymm0, %ymm2, %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %r10
	subq	$4, %rax
	jmp	.Lab2_l_vec
.Lab2_l_tail:
	testq	%rax, %rax
	jz	.Lab2_l_done
	vmovsd	(%r10), %xmm0
	vmulsd	%xmm0, %xmm2, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rax
	jmp	.Lab2_l_tail
.Lab2_l_done:

	addq	$8, %rdi			/* next tmp col */
	addq	%r8, %rsi			/* next C row */
	decq	%r11
	jnz	.Lab2_j

	addq	%r9, %r13			/* next tmp row */
	addq	%r8, %r14			/* next D row */
	decq	%r12
	jnz	.Lab2_row

	vzeroupper

	addq	$88, %rsp			/* undo subs */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
