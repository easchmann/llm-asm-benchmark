/*
 * jacobi2d - 2D Jacobi iteration for n x n matrices.
 *
 * Calling convention (System V, x86-64 Linux):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Uses AVX-256 (YMM) for vectorized interior updates,
 * with a scalar tail for remaining columns.
 */

	.text
	.globl jacobi2d
	.type  jacobi2d, @function

jacobi2d:
	pushq  %rbp
	movq   %rsp, %rbp
	pushq  %r15
	pushq  %r14
	pushq  %r13
	pushq  %r12
	pushq  %rbx
	subq   $16, %rsp

	/* Load 0.2 into XMM0 for scalar use */
	movsd  .Lzero_point_two(%rip), %xmm0

	/*
	 * Register assignments:
	 *   r12 = tsteps (loop counter)
	 *   r13 = n
	 *   r14 = n - 2 (upper bound for i and j)
	 *   r15 = row_stride in bytes = 8*n
	 *   rbx = A pointer
	 *   r8  = B pointer
	 */

	movq   %rdi, %r12       /* r12 = tsteps */
	movq   %rsi, %r13       /* r13 = n */
	movq   %rdx, %rbx       /* rbx = A */
	movq   %rcx, %r8        /* r8 = B */

	/* r15 = 8 * n */
	movq   %r13, %r15
	shlq   $3, %r15          /* r15 = 8 * n */

	/* r14 = n - 2 */
	movq   %r13, %r14
	subq   $2, %r14

.Louter_loop:
	/* r12 = remaining tsteps */
	testq  %r12, %r12
	jle    .Ldone

	/* Decrement tsteps */
	decq   %r12

	/*
	 * Pass 1: A -> B
	 * For each interior row i = 1 to n-2:
	 *   Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
	 */
	movq   $1, %r9          /* i = 1 */

.Lpass1_row_loop:
	cmpq   %r14, %r9
	ja     .Lpass2_start    /* if i > n-2, go to pass 2 */

	/*
	 * Compute row pointers:
	 *   A_row  = A + i * 8n   = rbx + r9 * r15
	 *   B_row  = B + i * 8n   = r8 + r9 * r15
	 *   upA    = A_row - r15
	 *   downA  = A_row + r15
	 */
	movq   %r9, %r10
	imulq  %r15, %r10       /* r10 = i * row_stride */

	/* A_row = rbx + r10 */
	leaq   (%rbx, %r10, 1), %r11   /* r11 = A_row */
	/* B_row = r8 + r10 */
	movq   %r10, %rax
	leaq   (%r8, %rax, 1), %rax    /* rax = B_row */

	/*
	 * Now set up column loop.
	 * Interior columns j = 1 to n-2.
	 * Vector loop: process 4 columns at a time while we have at least 4 columns left.
	 *
	 * Start j at 1.
	 * Vector loop condition: j + 3 <= n-2, i.e., j <= n-5, i.e., j <= r14 - 3.
	 * Scalar tail: remaining columns.
	 */
	movq   $1, %r10         /* j = 1 */

.Lpass1_vec_loop:
	/* Check if we can do a vector group of 4: need j+3 <= n-2, i.e., j <= n-5 */
	movq   %r14, %rax
	subq   $3, %rax          /* rax = n-2-3 = n-5 */
	cmpq   %rax, %r10
	ja     .Lpass1_scalar_tail  /* if j > n-5, go to scalar tail */

	/*
	 * Vector group for columns j, j+1, j+2, j+3.
	 *
	 * Byte offset for column j in a row = 8*j.
	 * We need to compute the base address for column j in each relevant row.
	 *
	 * Let col_offset = 8 * j.
	 */
	movq   %r10, %rax
	shlq   $3, %rax          /* rax = 8*j = byte offset for column j */

	/*
	 * Load the five YMM values:
	 *   center = A_row + col_offset           -> A[i][j..j+3]
	 *   up     = (A_row - r15) + col_offset   -> A[i-1][j..j+3]
	 *   down   = (A_row + r15) + col_offset   -> A[i+1][j..j+3]
	 *   left   = A_row + (col_offset - 8)     -> A[i][j-1..j+2]
	 *   right  = A_row + (col_offset + 8)     -> A[i][j+1..j+4]
	 *
	 * r11 = A_row
	 * rax = col_offset
	 */

	/*
	 * Compute upA = r11 - r15 and downA = r11 + r15.
	 */
	movq   %r11, %rdi       /* rdi = A_row (temp) */
	subq   %r15, %rdi       /* rdi = upA */
	movq   %r11, %rcx       /* rcx = A_row (temp) */
	addq   %r15, %rcx       /* rcx = downA */

	/* Now load: */
	vmovupd (%r11, %rax, 1), %ymm0       /* center: A[i][j..j+3] */
	vmovupd (%rdi, %rax, 1), %ymm1       /* up: A[i-1][j..j+3] */
	vmovupd (%rcx, %rax, 1), %ymm2       /* down: A[i+1][j..j+3] */

	/* left: A[i][j-1..j+2] = A_row + (col_offset - 8) */
	movq   %rax, %rdi
	subq   $8, %rdi          /* rdi = col_offset - 8 */
	vmovupd (%r11, %rdi, 1), %ymm3       /* left */

	/* right: A[i][j+1..j+4] = A_row + (col_offset + 8) */
	movq   %rax, %rdi
	addq   $8, %rdi          /* rdi = col_offset + 8 */
	vmovupd (%r11, %rdi, 1), %ymm4       /* right */

	/* Sum: ymm0 += ymm1; ymm0 += ymm2; ymm0 += ymm3; ymm0 += ymm4 */
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vaddpd %ymm4, %ymm0, %ymm0

	/* Multiply by 0.2: broadcast XMM0 to YMM, then multiply */
	vbroadcastsd .Lzero_point_two(%rip), %ymm1
	vmulpd %ymm1, %ymm0, %ymm0

	/* Store to B_row + col_offset */
	/* Recompute B_row: r8 + i*stride. We have r9 = i, r15 = stride. */
	movq   %r9, %rax
	imulq  %r15, %rax        /* rax = i * stride */
	movq   %r8, %rdi
	leaq   (%rdi, %rax, 1), %rdi   /* rdi = B_row */

	/* Need column offset again. It was in rax before we overwrote it.
	   Let me recompute: r10 = j, so col_offset = 8*j */
	movq   %r10, %rax
	shlq   $3, %rax          /* rax = 8*j */

	/* Store: B_row + col_offset */
	vmovupd (%rdi, %rax, 1), %ymm0

	/* j += 4 */
	addq   $4, %r10
	jmp    .Lpass1_vec_loop

.Lpass1_scalar_tail:
	/*
	 * Scalar loop for columns j = current r10 to n-2.
	 * For each j:
	 *   B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
	 */
.Lpass1_scalar_inner:
	cmpq   %r14, %r10
	ja     .Lpass1_next_row   /* if j > n-2, done with this row */

	/*
	 * Compute byte offset for column j.
	 * col_off = 8 * r10
	 */
	movq   %r10, %rax
	shlq   $3, %rax           /* rax = 8*j */

	/*
	 * r11 = A_row (still valid)
	 * upA = r11 - r15
	 * downA = r11 + r15
	 * B_row needs to be recomputed or saved.
	 */

	/* Load 5 values from A: center, up, down, left, right */
	/* center: A[i][j] */
	movsd  (%r11, %rax, 1), %xmm1
	/* up: A[i-1][j] */
	/* We need upA. Let me recompute: upA = r11 - r15 */
	movq   %r11, %rdi
	subq   %r15, %rdi
	movsd  (%rdi, %rax, 1), %xmm2
	/* down: A[i+1][j] */
	movq   %r11, %rcx
	addq   %r15, %rcx
	movsd  (%rcx, %rax, 1), %xmm3
	/* left: A[i][j-1] */
	movq   %rax, %rdi
	subq   $8, %rdi
	movsd  (%r11, %rdi, 1), %xmm4
	/* right: A[i][j+1] */
	movq   %rax, %rdi
	addq   $8, %rdi
	movsd  (%r11, %rdi, 1), %xmm5

	/* Sum */
	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm2
	addsd  %xmm4, %xmm2
	addsd  %xmm5, %xmm2

	/* Multiply by 0.2 (XMM0) */
	mulsd  %xmm0, %xmm2

	/* Store to B[i][j] */
	/* B_row = r8 + i*stride. r9 = i, r15 = stride. */
	movq   %r9, %rax
	imulq  %r15, %rax
	leaq   (%r8, %rax, 1), %rax   /* rax = B_row */

	/* Need column offset again: r10 = j, so col_offset = 8*j */
	movq   %r10, %rdi
	shlq   $3, %rdi                /* rdi = 8*j */
	movsd  %xmm2, (%rax, %rdi, 1)

	/* j += 1 */
	incq   %r10
	jmp    .Lpass1_scalar_inner

.Lpass1_next_row:
	incq   %r9
	jmp    .Lpass1_row_loop

.Lpass2_start:
	/*
	 * Pass 2: B -> A
	 * For each interior row i = 1 to n-2:
	 *   Compute A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
	 */
	movq   $1, %r9          /* i = 1 */

.Lpass2_row_loop:
	cmpq   %r14, %r9
	ja     .Lnext_tstep

	/*
	 * Same structure as pass 1 but read from B, write to A.
	 */
	movq   %r9, %r10
	imulq  %r15, %r10       /* r10 = i * row_stride */

	leaq   (%r8, %r10, 1), %r11   /* r11 = B_row */
	movq   %r10, %rax
	leaq   (%rbx, %rax, 1), %rax  /* rax = A_row */

	/* upB = B_row - r15, downB = B_row + r15 */
	movq   %r11, %rdi
	subq   %r15, %rdi       /* rdi = upB */
	movq   %r11, %rcx
	addq   %r15, %rcx       /* rcx = downB */

	movq   $1, %r10         /* j = 1 */

.Lpass2_vec_loop:
	/* Check if we can do a vector group of 4 */
	movq   %r14, %rax
	subq   $3, %rax          /* rax = n-5 */
	cmpq   %rax, %r10
	ja     .Lpass2_scalar_tail  /* if j > n-5, go to scalar tail */

	/*
	 * Vector group for columns j, j+1, j+2, j+3.
	 */
	movq   %r10, %rax
	shlq   $3, %rax          /* rax = 8*j */

	/* Load from B: center, up, down, left, right */
	vmovupd (%r11, %rax, 1), %ymm0       /* center: B[i][j..j+3] */
	vmovupd (%rdi, %rax, 1), %ymm1       /* up: B[i-1][j..j+3] */
	vmovupd (%rcx, %rax, 1), %ymm2       /* down: B[i+1][j..j+3] */

	/* left: B[i][j-1..j+2] */
	movq   %rax, %rdi
	subq   $8, %rdi
	vmovupd (%r11, %rdi, 1), %ymm3       /* left */

	/* right: B[i][j+1..j+4] */
	movq   %rax, %rdi
	addq   $8, %rdi
	vmovupd (%r11, %rdi, 1), %ymm4       /* right */

	/* Sum */
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vaddpd %ymm3, %ymm0, %ymm0
	vaddpd %ymm4, %ymm0, %ymm0

	/* Multiply by 0.2 */
	vbroadcastsd .Lzero_point_two(%rip), %ymm1
	vmulpd %ymm1, %ymm0, %ymm0

	/* Store to A_row + col_offset */
	/* A_row = rbx + i*stride. r9 = i, r15 = stride. */
	movq   %r9, %rax
	imulq  %r15, %rax
	leaq   (%rbx, %rax, 1), %rax   /* rax = A_row */

	/* Need column offset again: r10 = j, so col_offset = 8*j */
	movq   %r10, %rdi
	shlq   $3, %rdi                /* rdi = 8*j */
	vmovupd (%rax, %rdi, 1), %ymm0

	/* j += 4 */
	addq   $4, %r10
	jmp    .Lpass2_vec_loop

.Lpass2_scalar_tail:
	/*
	 * Scalar loop for columns j = current r10 to n-2.
	 */
.Lpass2_scalar_inner:
	cmpq   %r14, %r10
	ja     .Lpass2_next_row

	/* col_off = 8 * j */
	movq   %r10, %rax
	shlq   $3, %rax           /* rax = 8*j */

	/* Load 5 values from B: center, up, down, left, right */
	movsd  (%r11, %rax, 1), %xmm1       /* B[i][j] */
	movsd  (%rdi, %rax, 1), %xmm2       /* B[i-1][j] */
	movsd  (%rcx, %rax, 1), %xmm3       /* B[i+1][j] */
	movq   %rax, %rdi
	subq   $8, %rdi
	movsd  (%r11, %rdi, 1), %xmm4       /* B[i][j-1] */
	movq   %rax, %rdi
	addq   $8, %rdi
	movsd  (%r11, %rdi, 1), %xmm5       /* B[i][j+1] */

	/* Sum */
	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm2
	addsd  %xmm4, %xmm2
	addsd  %xmm5, %xmm2

	/* Multiply by 0.2 (XMM0) */
	mulsd  %xmm0, %xmm2

	/* Store to A[i][j] */
	/* A_row = rbx + i*stride. r9 = i, r15 = stride. */
	movq   %r9, %rax
	imulq  %r15, %rax
	leaq   (%rbx, %rax, 1), %rax   /* rax = A_row */

	/* Need column offset again: r10 = j, so col_offset = 8*j */
	movq   %r10, %rdi
	shlq   $3, %rdi                /* rdi = 8*j */
	movsd  %xmm2, (%rax, %rdi, 1)

	/* j += 1 */
	incq   %r10
	jmp    .Lpass2_scalar_inner

.Lpass2_next_row:
	incq   %r9
	jmp    .Lpass2_row_loop

.Lnext_tstep:
	jmp    .Louter_loop

.Ldone:
	addq   $16, %rsp
	popq   %rbx
	popq   %r12
	popq   %r13
	popq   %r14
	popq   %r15
	popq   %rbp
	ret

	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.Lzero_point_two:
	.quad 0.2

	.previous
