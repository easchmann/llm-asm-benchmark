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
  11. D    -> r12
*/

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments to callee-saved and other registers */
	movq	%rdi, %rbx      /* rbx = ni */
	movq	%rsi, %r12      /* r12 = nj */
	movq	%rdx, %r13      /* r13 = nk */
	movq	%rcx, %r14      /* r14 = nl */
	movq	%r8,  %r15      /* r15 = tmp */
	movq	%r9,  %r10      /* r10 = A   */
	movq	%r10, %r11      /* r11 = B   (r10 was B before we overwrote it? No: r9=A, r10=B, r11=C, r12=D) */
	/* Wait: r9=A, r10=B, r11=C, r12=D */
	/* I just did movq %r9, %r10 which set r10=A. Now I need B and C. */
	/* Let me save B, C, D first before overwriting. */

	/* Actually, let me be very careful. The original values are:
	   r9  = A
	   r10 = B
	   r11 = C
	   r12 = D
	   But I already did movq %r9, %r10, so r10 = A now.
	   And I need to save B (original r10) and C (original r11) and D (original r12).
	   Original r10 is lost. Let me fix by saving before overwriting.
	*/

	/* Let me pop everything and restart with correct order. */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx

	/* Correct order: save B, C, D to other regs BEFORE overwriting r10, r11, r12 */
	/* Original: r9=A, r10=B, r11=C, r12=D */
	/* Move them to: r10=A, r11=B, r14? No, let me use:
	   r10 = A (from r9)
	   r11 = B (from r10)  -- must do this BEFORE overwriting r10
	   rcx = C (from r11)
	   rdx = D (from r12)
	   Then: rbx=ni, r12=nj, r13=nk, r14=nl, r15=tmp */

	movq	%r10, %r11      /* r11 = B (save before overwriting r10) */
	movq	%r11, %rcx      /* rcx = C */
	movq	%r12, %rdx      /* rdx = D */

	/* Now safe to overwrite */
	movq	%r9,  %r10      /* r10 = A */
	/* r11 = B (already saved) */
	/* rcx = C (already saved) */
	/* rdx = D (already saved) */

	movq	%rdi, %rbx      /* rbx = ni */
	movq	%rsi, %r12      /* r12 = nj */
	movq	%rdx, %r13      /* r13 = nk */
	movq	%rcx, %r14      /* r14 = nl */
	movq	%r8,  %r15      /* r15 = tmp */
	/* r10 = A, r11 = B, rcx = C, rdx = D */
	/* xmm0 = alpha, xmm1 = beta */

	/* Step 1: tmp = alpha * A * B */
	/* For i in 0..ni-1, j in 0..nj-1:
	       sum = 0
	       for k in 0..nk-1: sum += A[i][k] * B[k][j]
	       tmp[i][j] = alpha * sum */

	movq	$0, %rax        /* i = 0 */

.Li1:
	cmpq	%rbx, %rax
	jge	.Ldone1

	movq	$0, %rdi        /* j = 0 */

.Lj1:
	cmpq	%r12, %rdi
	jge	.Lend1

	/* sum = 0.0 */
	movsd	0x0(%rip), %xmm4  /* Can't use $0.0, need to load zero */
	/* Actually, use xorpd to set to 0 */
	xorpd	%xmm4, %xmm4     /* xmm4 = 0.0 */

	movq	$0, %rsi        /* k = 0 */

.Lk1:
	cmpq	%r13, %rsi
	jge	.Lendk1

	/* A[i][k]: index = i*nk + k, address = r10 + index*8 */
	movq	%rax, %rbp
	imulq	%r13, %rbp      /* rbp = i * nk */
	addq	%rsi, %rbp      /* rbp = i*nk + k */
	leaq	(,%rbp,8), %rbp  /* rbp = offset in bytes */
	addq	%r10, %rbp      /* rbp = &A[i][k] */
	movsd	(%rbp), %xmm5   /* xmm5 = A[i][k] */

	/* B[k][j]: index = k*nj + j, address = r11 + index*8 */
	movq	%rsi, %rbp
	imulq	%r12, %rbp      /* rbp = k * nj */
	addq	%rdi, %rbp      /* rbp = k*nj + j */
	leaq	(,%rbp,8), %rbp  /* rbp = offset */
	addq	%r11, %rbp      /* rbp = &B[k][j] */
	movsd	(%rbp), %xmm6   /* xmm6 = B[k][j] */

	mulsd	%xmm6, %xmm5    /* xmm5 = A[i][k] * B[k][j] */
	addsd	%xmm5, %xmm4    /* xmm4 += product */

	incq	%rsi
	jmp	.Lk1

.Lendk1:
	/* tmp[i][j] = alpha * sum */
	mulsd	%xmm0, %xmm4    /* xmm4 = alpha * sum */

	/* Store to tmp[i][j]: index = i*nj + j */
	movq	%rax, %rbp
	imulq	%r12, %rbp      /* rbp = i * nj */
	addq	%rdi, %rbp      /* rbp = i*nj + j */
	leaq	(,%rbp,8), %rbp
	addq	%r15, %rbp      /* rbp = &tmp[i][j] */
	movsd	%xmm4, (%rbp)

	incq	%rdi
	jmp	.Lj1

.Lend1:
	incq	%rax
	jmp	.Li1

.Ldone1:
	/* Step 2: D = tmp * C + beta * D */
	/* For i in 0..ni-1, l in 0..nl-1:
	       sum = 0
	       for j in 0..nj-1: sum += tmp[i][j] * C[j][l]
	       D[i][l] = sum + beta * D[i][l] */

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

	/* tmp[i][j]: index = i*nj + j, address = r15 + index*8 */
	movq	%rax, %rbp
	imulq	%r12, %rbp
	addq	%rsi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%r15, %rbp
	movsd	(%rbp), %xmm5   /* xmm5 = tmp[i][j] */

	/* C[j][l]: index = j*nl + l, address = rcx + index*8 */
	movq	%rsi, %rbp
	imulq	%r14, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%rcx, %rbp
	movsd	(%rbp), %xmm6   /* xmm6 = C[j][l] */

	mulsd	%xmm6, %xmm5    /* xmm5 = tmp[i][j] * C[j][l] */
	addsd	%xmm5, %xmm4    /* xmm4 += product */

	incq	%rsi
	jmp	.Lj2

.Lendj2:
	/* D[i][l] = sum + beta * D[i][l] */
	/* Load D[i][l]: index = i*nl + l, address = rdx + index*8 */
	movq	%rax, %rbp
	imulq	%r14, %rbp
	addq	%rdi, %rbp
	leaq	(,%rbp,8), %rbp
	addq	%rdx, %rbp
	movsd	(%rbp), %xmm5   /* xmm5 = D[i][l] */
	mulsd	%xmm1, %xmm5    /* xmm5 = beta * D[i][l] */
	addsd	%xmm5, %xmm4    /* xmm4 = sum + beta*D[i][l] */
	movsd	%xmm4, (%rbp)   /* Store back */

	incq	%rdi
	jmp	.Ll2

.Lend2:
	incq	%rax
	jmp	.Li2

.Ldone2:
	/* Epilogue */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size mm2, .-mm2
