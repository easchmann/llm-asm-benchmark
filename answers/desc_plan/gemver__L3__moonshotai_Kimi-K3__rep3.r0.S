/*
 * gemver:
 *     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]          (update A, in place)
 *     x[j]    += beta * A[i][j] * y[i]  summed over i, then x[j] += z[j]
 *     w[i]    += alpha * A[i][j] * x[j]  summed over j
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * System V AMD64:
 *   n = rdi, alpha = xmm0, beta = xmm1
 *   A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
 *   w, x, y, z on the stack: [rsp+8], [rsp+16], [rsp+24], [rsp+32] at entry
 *
 * Register plan (after prologue):
 *   r10 = w, r11 = x, rbx = y, rbp = z
 *   r12 = i, r13 = current A row pointer, r14 = row stride (8*n bytes),
 *   r15 = n4 = n & -4 (4-wide vector bound), rax = j
 *   ymm4 = alpha x4, ymm5 = beta x4, ymm6/ymm7 = per-row broadcasts,
 *   ymm2/ymm3 = temporaries, ymm9 = A temp / dot-product accumulator,
 *   xmm8 = reduction scratch.  xmm0/xmm1 keep scalar alpha/beta.
 *
 * Only AVX1 forms are needed (all unaligned: vmovupd/vmovsd).  No FMA, so
 * every element keeps the exact C order of multiplies and adds.
 */

	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* stack arguments (return address + 6 pushed registers = 56 bytes) */
	movq	56(%rsp), %r10		/* r10 = w */
	movq	64(%rsp), %r11		/* r11 = x */
	movq	72(%rsp), %rbx		/* rbx = y */
	movq	80(%rsp), %rbp		/* rbp = z */

	/* derived constants */
	movq	%rdi, %r14
	shlq	$3, %r14		/* r14 = 8*n  (row stride in bytes) */
	movq	%rdi, %r15
	andq	$-4, %r15		/* r15 = n & -4  (vector loop bound) */

	/* ymm4 = {alpha,alpha,alpha,alpha}, ymm5 = {beta,beta,beta,beta}
	 * (AVX1 broadcast from a register: duplicate into both 128-bit lanes) */
	vunpcklpd %xmm0, %xmm0, %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm4
	vunpcklpd %xmm1, %xmm1, %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm5

/* ------------------------------------------------------------------ */
/* Phase 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]            */
/* ------------------------------------------------------------------ */
	xorl	%r12d, %r12d		/* i = 0 */
	movq	%rsi, %r13		/* r13 = &A[0][0] */
	testq	%rdi, %rdi
	jle	.Lp1_done
.Lp1_outer:
	vbroadcastsd (%rdx,%r12,8), %ymm6	/* ymm6 = u1[i] x4 */
	vbroadcastsd (%r8,%r12,8), %ymm7	/* ymm7 = u2[i] x4 */
	xorl	%eax, %eax		/* j = 0 */
	jmp	.Lp1_vchk
.Lp1_vec:				/* 4 doubles per iteration */
	vmovupd	(%rcx,%rax,8), %ymm2	/* v1[j..j+3] */
	vmulpd	%ymm2, %ymm6, %ymm2	/* u1[i] * v1[j] */
	vmovupd	(%r9,%rax,8), %ymm3	/* v2[j..j+3] */
	vmulpd	%ymm3, %ymm7, %ymm3	/* u2[i] * v2[j] */
	vmovupd	(%r13,%rax,8), %ymm9	/* A[i][j..j+3] */
	vaddpd	%ymm2, %ymm9, %ymm9	/* A + u1*v1 */
	vaddpd	%ymm3, %ymm9, %ymm9	/*     + u2*v2 */
	vmovupd	%ymm9, (%r13,%rax,8)
	addq	$4, %rax
.Lp1_vchk:
	cmpq	%r15, %rax
	jl	.Lp1_vec
	jmp	.Lp1_tchk
.Lp1_tail:				/* scalar remainder */
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm6, %xmm2	/* u1[i] * v1[j] */
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm7, %xmm3	/* u2[i] * v2[j] */
	vmovsd	(%r13,%rax,8), %xmm9
	vaddsd	%xmm2, %xmm9, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9
	vmovsd	%xmm9, (%r13,%rax,8)
	addq	$1, %rax
.Lp1_tchk:
	cmpq	%rdi, %rax
	jl	.Lp1_tail
	addq	%r14, %r13		/* advance to next row */
	addq	$1, %r12
	cmpq	%rdi, %r12
	jl	.Lp1_outer
.Lp1_done:

/* ------------------------------------------------------------------ */
/* Phase 2a: x[j] = x[j] + beta * A[i][j] * y[i]  (accumulate over i) */
/* ------------------------------------------------------------------ */
	xorl	%r12d, %r12d		/* i = 0 */
	movq	%rsi, %r13		/* r13 = &A[0][0] */
	testq	%rdi, %rdi
	jle	.Lp2a_done
.Lp2a_outer:
	vbroadcastsd (%rbx,%r12,8), %ymm6	/* ymm6 = y[i] x4 */
	xorl	%eax, %eax		/* j = 0 */
	jmp	.Lp2a_vchk
.Lp2a_vec:
	vmovupd	(%r13,%rax,8), %ymm2	/* A[i][j..j+3] */
	vmulpd	%ymm2, %ymm5, %ymm2	/* beta * A        (C order) */
	vmulpd	%ymm6, %ymm2, %ymm2	/*         * y[i]  */
	vmovupd	(%r11,%rax,8), %ymm3	/* x[j..j+3] */
	vaddpd	%ymm2, %ymm3, %ymm3	/* x += ... */
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
.Lp2a_vchk:
	cmpq	%r15, %rax
	jl	.Lp2a_vec
	jmp	.Lp2a_tchk
.Lp2a_tail:
	vmovsd	(%r13,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2	/* beta * A */
	vmulsd	%xmm6, %xmm2, %xmm2	/*      * y[i] */
	vmovsd	(%r11,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	addq	$1, %rax
.Lp2a_tchk:
	cmpq	%rdi, %rax
	jl	.Lp2a_tail
	addq	%r14, %r13		/* advance to next row */
	addq	$1, %r12
	cmpq	%rdi, %r12
	jl	.Lp2a_outer
.Lp2a_done:

/* ------------------------------------------------------------------ */
/* Phase 2b: x[j] = x[j] + z[j]                                       */
/* ------------------------------------------------------------------ */
	xorl	%eax, %eax		/* j = 0 */
	jmp	.Lp2b_vchk
.Lp2b_vec:
	vmovupd	(%rbp,%rax,8), %ymm2	/* z[j..j+3] */
	vmovupd	(%r11,%rax,8), %ymm3	/* x[j..j+3] */
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
.Lp2b_vchk:
	cmpq	%r15, %rax
	jl	.Lp2b_vec
	jmp	.Lp2b_tchk
.Lp2b_tail:
	vmovsd	(%rbp,%rax,8), %xmm2
	vmovsd	(%r11,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	addq	$1, %rax
.Lp2b_tchk:
	cmpq	%rdi, %rax
	jl	.Lp2b_tail

/* ------------------------------------------------------------------ */
/* Phase 3:  w[i] = w[i] + alpha * sum_j (A[i][j] * x[j])             */
/* ------------------------------------------------------------------ */
	xorl	%r12d, %r12d		/* i = 0 */
	movq	%rsi, %r13		/* r13 = &A[0][0] */
	testq	%rdi, %rdi
	jle	.Lp3_done
.Lp3_outer:
	vxorpd	%ymm9, %ymm9, %ymm9	/* accumulator = 0 */
	xorl	%eax, %eax		/* j = 0 */
	jmp	.Lp3_vchk
.Lp3_vec:
	vmovupd	(%r13,%rax,8), %ymm2	/* A[i][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm2	/* alpha * A       (C order) */
	vmovupd	(%r11,%rax,8), %ymm3	/* x[j..j+3] */
	vmulpd	%ymm3, %ymm2, %ymm2	/*         * x     */
	vaddpd	%ymm2, %ymm9, %ymm9	/* acc += ... */
	addq	$4, %rax
.Lp3_vchk:
	cmpq	%r15, %rax
	jl	.Lp3_vec
	/* horizontal reduction: ymm9 four lanes -> xmm9 lane 0 */
	vextractf128 $1, %ymm9, %xmm8
	vaddpd	%xmm8, %xmm9, %xmm9
	vunpckhpd %xmm9, %xmm9, %xmm8
	vaddsd	%xmm8, %xmm9, %xmm9
	jmp	.Lp3_tchk
.Lp3_tail:
	vmovsd	(%r13,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2	/* alpha * A */
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2	/*         * x */
	vaddsd	%xmm2, %xmm9, %xmm9	/* acc += ... */
	addq	$1, %rax
.Lp3_tchk:
	cmpq	%rdi, %rax
	jl	.Lp3_tail
	/* w[i] += acc */
	vmovsd	(%r10,%r12,8), %xmm3
	vaddsd	%xmm9, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r12,8)
	addq	%r14, %r13		/* advance to next row */
	addq	$1, %r12
	cmpq	%rdi, %r12
	jl	.Lp3_outer
.Lp3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
