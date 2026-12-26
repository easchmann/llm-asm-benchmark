/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T (A x), where A is m x n row-major.
 * tmp (length m) is used as scratch for A x.
 *
 * System V AMD64 args:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register map (after prologue):
 *   r12 = m, r13 = n, r14 = A, r15 = x, rbx = y, rbp = tmp
 *   r10 = n*8 (row stride in bytes), r11 = n & -4 (vector trip bound)
 *   rcx = i (row index), rdx = j (column index), rax = &A[i*n]
 *   ymm0 = dot accumulator, ymm3 = broadcast tmp[i], ymm4 = 0.0
 *
 * AVX only (256-bit, 4 doubles/vector); no FMA, no AVX-512. Leaf function.
 */
	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = A */
	movq	%rcx, %r15		/* r15 = x */
	movq	%r8,  %rbx		/* rbx = y */
	movq	%r9,  %rbp		/* rbp = tmp */

	leaq	(,%r13,8), %r10		/* r10 = n*8 bytes per row */
	movq	%r13, %r11
	andq	$-4, %r11		/* r11 = floor(n/4)*4 */

	vxorpd	%ymm4, %ymm4, %ymm4	/* ymm4 = 0.0 */

	/* ---------- Pass 0: y[0..n) = 0 ---------- */
	xorl	%edx, %edx		/* j = 0 */
.Lzero_vec:
	cmpq	%r11, %rdx
	jge	.Lzero_scal
	vmovupd	%ymm4, (%rbx,%rdx,8)	/* y[j..j+3] = 0 */
	addq	$4, %rdx
	jmp	.Lzero_vec
.Lzero_scal:
	cmpq	%r13, %rdx
	jge	.Lpass1_init
	vmovsd	%xmm4, (%rbx,%rdx,8)	/* y[j] = 0 */
	addq	$1, %rdx
	jmp	.Lzero_scal

	/* ---------- Pass 1: tmp[i] = dot(A[i,:], x) ---------- */
.Lpass1_init:
	xorl	%ecx, %ecx		/* i = 0 */
	movq	%r14, %rax		/* rax = &A[0] */
.Lp1_row:
	cmpq	%r12, %rcx
	jge	.Lpass2_init
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc = 0 */
	xorl	%edx, %edx		/* j = 0 */
.Lp1_vec:
	cmpq	%r11, %rdx
	jge	.Lp1_reduce
	vmovupd	(%rax,%rdx,8), %ymm1	/* A[i*n+j..j+3] */
	vmulpd	(%r15,%rdx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rdx
	jmp	.Lp1_vec
.Lp1_reduce:				/* horizontal sum of ymm0 -> xmm0 */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_scal:
	cmpq	%r13, %rdx
	jge	.Lp1_store
	vmovsd	(%rax,%rdx,8), %xmm1	/* A[i*n+j] */
	vmulsd	(%r15,%rdx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rdx
	jmp	.Lp1_scal
.Lp1_store:
	vmovsd	%xmm0, (%rbp,%rcx,8)	/* tmp[i] = dot */
	addq	%r10, %rax		/* advance to next row */
	addq	$1, %rcx
	jmp	.Lp1_row

	/* ---------- Pass 2: y[j] += A[i,j] * tmp[i] ---------- */
.Lpass2_init:
	xorl	%ecx, %ecx		/* i = 0 */
	movq	%r14, %rax		/* rax = &A[0] */
.Lp2_row:
	cmpq	%r12, %rcx
	jge	.Ldone
	vbroadcastsd (%rbp,%rcx,8), %ymm3	/* ymm3 = tmp[i] in all lanes */
	xorl	%edx, %edx		/* j = 0 */
.Lp2_vec:
	cmpq	%r11, %rdx
	jge	.Lp2_scal
	vmovupd	(%rax,%rdx,8), %ymm1	/* A[i*n+j..j+3] */
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%rbx,%rdx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rdx,8)	/* y[j..j+3] += ... */
	addq	$4, %rdx
	jmp	.Lp2_vec
.Lp2_scal:
	cmpq	%r13, %rdx
	jge	.Lp2_next
	vmovsd	(%rax,%rdx,8), %xmm1	/* A[i*n+j] */
	vmulsd	%xmm3, %xmm1, %xmm1	/* low lane holds tmp[i] */
	vaddsd	(%rbx,%rdx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rdx,8)	/* y[j] += ... */
	addq	$1, %rdx
	jmp	.Lp2_scal
.Lp2_next:
	addq	%r10, %rax		/* advance to next row */
	addq	$1, %rcx
	jmp	.Lp2_row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	atax, .-atax
	.section .note.GNU-stack,"",@progbits
