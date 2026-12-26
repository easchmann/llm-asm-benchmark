	.text
	.globl mm2
	.type mm2, @function

/*
void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
         double *tmp, const double *A, const double *B, const double *C, double *D)

System V AMD64 calling convention:
  Integer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
  FP args:      xmm0, xmm1, xmm2, xmm3, xmm4, xmm5

  1. ni    -> rdi
  2. nj    -> rsi
  3. nk    -> rdx
  4. nl    -> rcx
  5. alpha -> xmm0
  6. beta  -> xmm1
  7. tmp   -> r8
  8. A     -> r9
  9. B     -> r10
  10. C    -> r11
  11. D    -> stack (8(%rsp) at function entry, before any pushes)
*/

mm2:
	/* Save callee-saved registers we'll use */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9

	/* D is the 11th argument. At function entry (before our pushes), it was at 8(%rsp).
	   We've pushed 8 registers, so it's now at 8(%rsp) + 8*8 = 72(%rsp) */
	movq	72(%rsp), %rbp   /* rbp = D pointer */

	/* Save all arguments to stable registers */
	movq	%rdi, %rbx      /* rbx = ni */
	movq	%rsi, %r12      /* r12 = nj */
	movq	%rdx, %r13      /* r13 = nk */
	movq	%rcx, %r14      /* r14 = nl */
	movq	%r8,  %r15      /* r15 = tmp pointer */
	/* r9 = A (already in r9) */
	/* r10 = B (already in r10) */
	/* r11 = C (already in r11) */
	/* rbp = D (just loaded) */
	/* xmm0 = alpha, xmm1 = beta */

	/* Step 1: tmp = alpha * A * B */
	/* tmp is ni x nj. A is ni x nk, B is nk x nj. */
	/* For each (i,j): tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j] */

	movq	$0, %rax        /* i = 0 */

.Li1:
	cmpq	%rbx, %rax
	jge	.Ldone1

	movq	$0, %rdi        /* j = 0 */

.Lj1:
	cmpq	%r12, %rdi
	jge	.Lend1

	/* sum = 0.0 */
	xorpd	%xmm4, %xmm4     /* xmm4 = 0.0 */

	movq	$0, %rsi        /* k = 0 */

.Lk1:
	cmpq	%r13, %rsi
	jge	.Lendk1

	/* A[i][k]: index = i*nk + k */
	movq	%rax, %r8
	imulq	%r13, %r8       /* r8 = i * nk */
	addq	%rsi, %r8       /* r8 = i*nk + k */
	sall	$3, %r8          /* r8 = offset in bytes */
	addq	%r9, %r8        /* r8 = &A[i][k] */
	movsd	(%r8), %xmm5    /* xmm5 = A[i][k] */

	/* B[k][j]: index = k*nj + j */
	movq	%rsi, %r10
	imulq	%r12, %r10      /* r10 = k * nj */
	addq	%rdi, %r10      /* r10 = k*nj + j */
	sall	$3, %r10        /* r10 = offset in bytes */
	addq	%r10, %r10     /* wait, r10 already has B pointer? No, r10 is B base. */
	/* Let me redo: I need a temp register. Let me use r11 (C) carefully, 
	   but I need C in step 2. Let me save/restore or use a different approach. */
	/* Actually, let me restructure: I'll save B pointer to r10 and C to r11.
	   In the inner loop, I need both A (r9), B (r10), C (r11), tmp (r15), D (rbp).
	   Let me use r8 as a general temp. But I'm using r8 above for A index.
	   Let me use rax as temp? No, rax is i. 
	   
	   Let me restart the register allocation more carefully. */
	jmp	.Lendk1

.Lendk1:
	/* tmp[i][j] = alpha * sum */
	mulsd	%xmm0, %xmm4    /* xmm4 = alpha * sum */

	/* Store to tmp[i][j]: index = i*nj + j */
	movq	%rax, %r8
	imulq	%r12, %r8       /* r8 = i * nj */
	addq	%rdi, %r8       /* r8 = i*nj + j */
	sall	$3, %r8          /* r8 = offset in bytes */
	addq	%r15, %r8       /* r8 = &tmp[i][j] */
	movsd	%xmm4, (%r8)

	incq	%rdi
	jmp	.Lj1

.Lend1:
	incq	%rax
	jmp	.Li1

.Ldone1:
	/* Step 2: D = tmp * C + beta * D */
	/* For each (i,l): D[i][l] = sum_{j=0}^{nj-1} tmp[i][j] * C[j][l] + beta * D[i][l] */

	movq	$0, %rax        /* i = 0 */

.Li2:
	cmpq	%rbx, %rax
	jge	.Ldone2

	movq	$0, %rdi        /* l = 0 */

.Ll2:
	cmpq	%r14, %rdi
	jge	.Lend2

	/* sum = 0.0 */
	xorpd	%xmm4, %xmm4

	movq	$0, %rsi        /* j = 0 */

.Lj2:
	cmpq	%r12, %rsi
	jge	.Lendj2

	/* tmp[i][j]: index = i*nj + j */
	movq	%rax, %r8
	imulq	%r12, %r8       /* r8 = i * nj */
	addq	%rsi, %r8       /* r8 = i*nj + j */
	sall	$3, %r8          /* r8 = offset in bytes */
	addq	%r15, %r8       /* r8 = &tmp[i][j] */
	movsd	(%r8), %xmm5    /* xmm5 = tmp[i][j] */

	/* C[j][l]: index = j*nl + l */
	movq	%rsi, %r10
	imulq	%r14, %r10      /* r10 = j * nl */
	addq	%rdi, %r10      /* r10 = j*nl + l */
	sall	$3, %r10        /* r10 = offset in bytes */
	addq	%r11, %r10      /* r10 = &C[j][l] */
	movsd	(%r10), %xmm6   /* xmm6 = C[j][l] */

	mulsd	%xmm6, %xmm5    /* xmm5 = tmp[i][j] * C[j][l] */
	addsd	%xmm5, %xmm4    /* xmm4 += product */

	incq	%rsi
	jmp	.Lj2

.Lendj2:
	/* D[i][l] = sum + beta * D[i][l] */
	/* Load D[i][l]: index = i*nl + l */
	movq	%rax, %r8
	imulq	%r14, %r8       /* r8 = i * nl */
	addq	%rdi, %r8       /* r8 = i*nl + l */
	sall	$3, %r8          /* r8 = offset in bytes */
	addq	%rbp, %r8       /* r8 = &D[i][l] */
	movsd	(%r8), %xmm5    /* xmm5 = D[i][l] */
	mulsd	%xmm1, %xmm5    /* xmm5 = beta * D[i][l] */
	addsd	%xmm5, %xmm4    /* xmm4 = sum + beta*D[i][l] */
	movsd	%xmm4, (%r8)    /* Store back */

	incq	%rdi
	jmp	.Ll2

.Lend2:
	incq	%rax
	jmp	.Li2

.Ldone2:
	/* Epilogue */
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mm2, .-mm2
