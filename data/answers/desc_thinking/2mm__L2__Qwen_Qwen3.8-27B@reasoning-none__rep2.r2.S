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
  11. D    -> r12 (stack)
*/

mm2:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	/* Load D from stack: it's the 11th argument, at 8(%rsp) after our pushes */
	/* Actually, let me count: we pushed 8 registers (rbx,r12,r13,r14,r15,r11,r10,r9)
	   Wait, I pushed: rbx, r12, r13, r14, r15, r11, r10, r9, r8 - that's 9 pushes.
	   Let me redo this more carefully. */

	/* Let me use a cleaner approach: save all needed registers */
	/* Pop what I just pushed to reset, then do it properly */
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	/* Save caller-saved integer registers we need and set up callee-saved */
	/* Arguments at entry:
	   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, r10=B, r11=C
	   D is the 11th arg, on the stack at 8(%rsp) (after return address)
	   Actually with System V, args 1-6 in regs, 7+ on stack.
	   Args: ni(1),nj(2),nk(3),nl(4),alpha(5-xmm0),beta(6-xmm1),tmp(7),A(8),B(9),C(10),D(11)
	   Wait: FP args also count in the argument order.
	   Args in order: ni(rdi), nj(rsi), nk(rdx), nl(rcx), alpha(xmm0), beta(xmm1), tmp(r8), A(r9), B(r10), C(r11), D(stack)
	   So D is at 8(%rsp) after the function entry (after return address).
	*/

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9

	/* D is at 8(%rsp) + 8*8 = 72(%rsp)? Let's think.
	   After push rbp etc, the stack has:
	   [rsp]    = return addr? No, the return address was pushed before we entered.
	   At function entry, [rsp] = return address, [rsp+8] = D (11th arg)
	   After 8 pushes: [rsp] = r9, [rsp+8] = r10, [rsp+16] = r11, [rsp+24] = r15,
	   [rsp+32] = r14, [rsp+40] = r13, [rsp+48] = r12, [rsp+56] = rbx,
	   [rsp+64] = return addr, [rsp+72] = D
	   So D = 72(%rsp) */
	movq	72(%rsp), %rbp   /* rbp = D */

	/* Save args to registers */
	movq	%rdi, %rbx      /* rbx = ni */
	movq	%rsi, %r12      /* r12 = nj */
	movq	%rdx, %r13      /* r13 = nk */
	movq	%rcx, %r14      /* r14 = nl */
	movq	%r8,  %r15      /* r15 = tmp */
	/* r9 = A (already there) */
	/* r10 = B (already there) */
	/* r11 = C (already there) */
	/* rbp = D */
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
	xorpd	%xmm4, %xmm4     /* xmm4 = 0.0 */

	movq	$0, %rsi        /* k = 0 */

.Lk1:
	cmpq	%r13, %rsi
	jge	.Lendk1

	/* A[i][k]: index = i*nk + k */
	movq	%rax, %rcx
	imulq	%r13, %rcx      /* rcx = i * nk */
	addq	%rsi, %rcx      /* rcx = i*nk + k */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%r9, %rcx       /* rcx = &A[i][k] */
	movsd	(%rcx), %xmm5   /* xmm5 = A[i][k] */

	/* B[k][j]: index = k*nj + j */
	movq	%rsi, %rcx
	imulq	%r12, %rcx      /* rcx = k * nj */
	addq	%rdi, %rcx      /* rcx = k*nj + j */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%r10, %rcx      /* rcx = &B[k][j] */
	movsd	(%rcx), %xmm6   /* xmm6 = B[k][j] */

	mulsd	%xmm6, %xmm5    /* xmm5 = A[i][k] * B[k][j] */
	addsd	%xmm5, %xmm4    /* xmm4 += product */

	incq	%rsi
	jmp	.Lk1

.Lendk1:
	/* tmp[i][j] = alpha * sum */
	mulsd	%xmm0, %xmm4    /* xmm4 = alpha * sum */

	/* Store to tmp[i][j]: index = i*nj + j */
	movq	%rax, %rcx
	imulq	%r12, %rcx      /* rcx = i * nj */
	addq	%rdi, %rcx      /* rcx = i*nj + j */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%r15, %rcx      /* rcx = &tmp[i][j] */
	movsd	%xmm4, (%rcx)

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

	/* tmp[i][j]: index = i*nj + j */
	movq	%rax, %rcx
	imulq	%r12, %rcx      /* rcx = i * nj */
	addq	%rsi, %rcx      /* rcx = i*nj + j */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%r15, %rcx      /* rcx = &tmp[i][j] */
	movsd	(%rcx), %xmm5   /* xmm5 = tmp[i][j] */

	/* C[j][l]: index = j*nl + l */
	movq	%rsi, %rcx
	imulq	%r14, %rcx      /* rcx = j * nl */
	addq	%rdi, %rcx      /* rcx = j*nl + l */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%r11, %rcx      /* rcx = &C[j][l] */
	movsd	(%rcx), %xmm6   /* xmm6 = C[j][l] */

	mulsd	%xmm6, %xmm5    /* xmm5 = tmp[i][j] * C[j][l] */
	addsd	%xmm5, %xmm4    /* xmm4 += product */

	incq	%rsi
	jmp	.Lj2

.Lendj2:
	/* D[i][l] = sum + beta * D[i][l] */
	/* Load D[i][l]: index = i*nl + l */
	movq	%rax, %rcx
	imulq	%r14, %rcx      /* rcx = i * nl */
	addq	%rdi, %rcx      /* rcx = i*nl + l */
	sall	$3, %rcx         /* rcx = offset in bytes */
	addq	%rbp, %rcx      /* rcx = &D[i][l] */
	movsd	(%rcx), %xmm5   /* xmm5 = D[i][l] */
	mulsd	%xmm1, %xmm5    /* xmm5 = beta * D[i][l] */
	addsd	%xmm5, %xmm4    /* xmm4 = sum + beta*D[i][l] */
	movsd	%xmm4, (%rcx)   /* Store back */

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
