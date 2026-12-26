/* --------------------------------------------------------------------
 * gemver.S -- x86-64, System V AMD64 ABI, GNU as, AT&T syntax
 *
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Arguments:
 *   %rdi = n        %xmm0 = alpha   %xmm1 = beta
 *   %rsi = A        %rdx  = u1      %rcx  = v1
 *   %r8  = u2       %r9   = v2
 *   8(%rsp) = w   16(%rsp) = x   24(%rsp) = y   32(%rsp) = z
 *
 * Leaf function: no pushes and no %rsp adjustment, so the stack
 * argument offsets stay valid for the whole body.  The 128-byte red
 * zone below %rsp holds nvec = n & ~3 at -24(%rsp).
 *
 * Vectorization: AVX, 256-bit (4 doubles per vector), VEX-encoded
 * scalar tails, unaligned loads/stores.  No calls.  Uses only
 * caller-saved registers.
 *
 * Phases 1-3 reproduce the reference operation order exactly
 * (phase 2 with interchanged j/i loops: for each x[i] the additions
 * still occur in ascending j order).  Phase 4 keeps the per-term
 * grouping (alpha*A)*x but accumulates the dot product in 4 partial
 * sums, reassociating the inner addition chain.
 * -------------------------------------------------------------------- */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	/* nvec = n & ~3  ->  red zone */
	movq	%rdi, %rax
	andq	$-4, %rax
	movq	%rax, -24(%rsp)

	/* ymm1 = [beta,beta,beta,beta];  xmm1 low lane stays scalar beta */
	vunpcklpd	%xmm1, %xmm1, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1
	/* ymm0 = [alpha,alpha,alpha,alpha]; xmm0 low lane stays scalar alpha */
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

/* ------------------------------------------------------------------ */
/* Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]             */
/*   %rax = i, %r10 = &A[i*n], %r11 = j                               */
/*   %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2                         */
/* ------------------------------------------------------------------ */
	xorl	%eax, %eax
	movq	%rsi, %r10
.Lp1_outer:
	cmpq	%rdi, %rax
	jge	.Lp1_done
	vbroadcastsd	(%rdx,%rax,8), %ymm2	/* u1[i] in all lanes */
	vbroadcastsd	(%r8,%rax,8), %ymm3	/* u2[i] in all lanes */
	xorl	%r11d, %r11d
	.p2align 4
.Lp1_vec:
	cmpq	-24(%rsp), %r11
	jge	.Lp1_tail
	vmovupd	(%r10,%r11,8), %ymm4		/* A[i][j..j+3]      */
	vmovupd	(%rcx,%r11,8), %ymm5		/* v1[j..j+3]        */
	vmulpd	%ymm2, %ymm5, %ymm5		/* u1[i]*v1[j]       */
	vaddpd	%ymm4, %ymm5, %ymm5		/* A + u1*v1         */
	vmovupd	(%r9,%r11,8), %ymm6		/* v2[j..j+3]        */
	vmulpd	%ymm3, %ymm6, %ymm6		/* u2[i]*v2[j]       */
	vaddpd	%ymm5, %ymm6, %ymm6		/* (A + u1*v1) + u2*v2 */
	vmovupd	%ymm6, (%r10,%r11,8)
	addq	$4, %r11
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%rdi, %r11
	jge	.Lp1_row
	vmovsd	(%r10,%r11,8), %xmm4
	vmovsd	(%rcx,%r11,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	(%r9,%r11,8), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r10,%r11,8)
	addq	$1, %r11
	jmp	.Lp1_tail
.Lp1_row:
	leaq	(%r10,%rdi,8), %r10		/* advance row by n*8 bytes */
	addq	$1, %rax
	jmp	.Lp1_outer
.Lp1_done:

/* ------------------------------------------------------------------ */
/* Phase 2: x[i] += beta * A[j*n+i] * y[j]                            */
/* Loops interchanged (j outer): for each i the additions still       */
/* occur in ascending j order -- bit-identical to the reference.      */
/*   %rcx = j, %rdx = &A[j*n], %rax = i, %r8 = x, %r9 = y             */
/* ------------------------------------------------------------------ */
	movq	16(%rsp), %r8			/* x */
	movq	24(%rsp), %r9			/* y */
	xorl	%ecx, %ecx
	movq	%rsi, %rdx
.Lp2_outer:
	cmpq	%rdi, %rcx
	jge	.Lp2_done
	vbroadcastsd	(%r9,%rcx,8), %ymm5	/* y[j] in all lanes */
	xorl	%eax, %eax
	.p2align 4
.Lp2_vec:
	cmpq	-24(%rsp), %rax
	jge	.Lp2_tail
	vmovupd	(%rdx,%rax,8), %ymm4		/* A[j][i..i+3]  */
	vmulpd	%ymm1, %ymm4, %ymm4		/* * beta        */
	vmulpd	%ymm5, %ymm4, %ymm4		/* * y[j]        */
	vmovupd	(%r8,%rax,8), %ymm6		/* x[i..i+3]     */
	vaddpd	%ymm6, %ymm4, %ymm4		/* x + term      */
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%rdi, %rax
	jge	.Lp2_row
	vmovsd	(%rdx,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r8,%rax,8), %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_tail
.Lp2_row:
	leaq	(%rdx,%rdi,8), %rdx
	addq	$1, %rcx
	jmp	.Lp2_outer
.Lp2_done:

/* ------------------------------------------------------------------ */
/* Phase 3: x[i] += z[i]                                              */
/*   %r8 = x (still valid), %r10 = z, %rax = i                        */
/* ------------------------------------------------------------------ */
	movq	32(%rsp), %r10			/* z */
	xorl	%eax, %eax
	.p2align 4
.Lp3_vec:
	cmpq	-24(%rsp), %rax
	jge	.Lp3_tail
	vmovupd	(%r8,%rax,8), %ymm4
	vaddpd	(%r10,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lp3_vec
.Lp3_tail:
	cmpq	%rdi, %rax
	jge	.Lp3_done
	vmovsd	(%r8,%rax,8), %xmm4
	vaddsd	(%r10,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	addq	$1, %rax
	jmp	.Lp3_tail
.Lp3_done:

/* ------------------------------------------------------------------ */
/* Phase 4: w[i] += alpha * A[i*n+j] * x[j]   (row-wise dot product)  */
/*   %rcx = i, %rdx = &A[i*n], %rax = j, %r11 = w, %r8 = x            */
/*   %ymm7 = 4 partial sums                                           */
/* ------------------------------------------------------------------ */
	movq	8(%rsp), %r11			/* w */
	xorl	%ecx, %ecx
	movq	%rsi, %rdx
.Lp4_outer:
	cmpq	%rdi, %rcx
	jge	.Lp4_done
	vxorpd	%ymm7, %ymm7, %ymm7		/* accumulator = 0 */
	xorl	%eax, %eax
	.p2align 4
.Lp4_vec:
	cmpq	-24(%rsp), %rax
	jge	.Lp4_reduce
	vmovupd	(%rdx,%rax,8), %ymm4		/* A[i][j..j+3] */
	vmulpd	%ymm0, %ymm4, %ymm4		/* * alpha      */
	vmovupd	(%r8,%rax,8), %ymm6		/* x[j..j+3]    */
	vmulpd	%ymm4, %ymm6, %ymm6		/* (alpha*A)*x  */
	vaddpd	%ymm7, %ymm6, %ymm7		/* accumulate   */
	addq	$4, %rax
	jmp	.Lp4_vec
.Lp4_reduce:
	/* Horizontal sum ymm7 -> xmm7 low lane.  Must be done BEFORE the
	 * scalar tail: scalar vaddsd zeroes bits 128-255 of ymm7. */
	vextractf128	$1, %ymm7, %xmm6
	vaddpd	%xmm6, %xmm7, %xmm7
	vunpckhpd	%xmm7, %xmm7, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm7
.Lp4_tail:
	cmpq	%rdi, %rax
	jge	.Lp4_store
	vmovsd	(%rdx,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4		/* alpha*A[i][j] */
	vmovsd	(%r8,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6		/* * x[j]        */
	vaddsd	%xmm7, %xmm6, %xmm7		/* accumulate    */
	addq	$1, %rax
	jmp	.Lp4_tail
.Lp4_store:
	vmovsd	(%r11,%rcx,8), %xmm4
	vaddsd	%xmm7, %xmm4, %xmm4		/* w[i] + sum */
	vmovsd	%xmm4, (%r11,%rcx,8)
	leaq	(%rdx,%rdi,8), %rdx
	addq	$1, %rcx
	jmp	.Lp4_outer
.Lp4_done:

	vzeroupper
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
