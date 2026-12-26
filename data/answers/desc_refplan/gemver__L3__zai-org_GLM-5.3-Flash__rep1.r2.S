# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V: n in rdi, A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9;
# alpha in xmm0, beta in xmm1; w, x, y, z on the stack at 8, 16, 24, 32
# bytes above rsp on entry.
# After pushing 6 callee-saved regs (48 bytes): w at 56(%rsp), x at 64,
# y at 72, z at 80.
	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp

	movq	56(%rsp), %r10		/* r10 = w */
	movq	64(%rsp), %r11		/* r11 = x */
	movq	72(%rsp), %rbx		/* rbx = y */
	movq	80(%rsp), %r12		/* r12 = z */

	/* rdi = n (kept), rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
	/* xmm0 = alpha, xmm1 = beta (kept live across all steps)       */
	movq	%rdi, %rbp
	shlq	$3, %rbp		/* rbp = 8*n = row stride in bytes */
	movq	%rdi, %r15
	andq	$-4, %r15		/* r15 = n & ~3 : vector loop bound */

	/* ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---- */
	movq	%rsi, %r13		/* r13 = current row of A */
	xorl	%r14d, %r14d		/* r14 = i */
.L1_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm3	/* u1[i] broadcast */
	vbroadcastsd	(%r8,%r14,8), %ymm4	/* u2[i] broadcast */
	xorl	%eax, %eax		/* rax = column index j */
.L1_vec:
	cmpq	%r15, %rax
	jae	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm2	/* A[i][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm5	/* v1[j..]      */
	vmovupd	(%r9,%rax,8), %ymm6	/* v2[j..]      */
	vmulpd	%ymm5, %ymm3, %ymm7	/* u1[i]*v1     */
	vaddpd	%ymm2, %ymm7, %ymm7	/* + A          */
	vmulpd	%ymm6, %ymm4, %ymm2	/* u2[i]*v2     */
	vaddpd	%ymm2, %ymm7, %ymm7	/* +            */
	vmovupd	%ymm7, (%r13,%rax,8)
	addq	$4, %rax		/* next 4 columns */
	jmp	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jae	.L1_next
	movsd	(%r13,%rax,8), %xmm2
	movsd	(%rcx,%rax,8), %xmm5
	mulsd	%xmm3, %xmm5		/* u1[i]*v1[j] */
	addsd	%xmm2, %xmm5
	movsd	(%r9,%rax,8), %xmm6
	mulsd	%xmm4, %xmm6		/* u2[i]*v2[j] */
	addsd	%xmm6, %xmm5
	movsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	addq	%rbp, %r13		/* next row: stride 8*n bytes */
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L1_row

	/* ---------------- Step 2: x[c] += beta * A[r][c] * y[r] ----------- */
	movq	%rsi, %r13
	xorl	%r14d, %r14d		/* r14 = r */
.L2_row:
	movsd	(%rbx,%r14,8), %xmm5
	mulsd	%xmm1, %xmm5		/* t = beta * y[r] */
	vbroadcastsd	%xmm5, %ymm5
	xorl	%eax, %eax
.L2_vec:
	cmpq	%r15, %rax
	jae	.L2_tail
	vmovupd	(%r13,%rax,8), %ymm2	/* A[r][c..c+3] */
	vmulpd	%ymm5, %ymm2, %ymm2	/* t * A        */
	vaddpd	(%r11,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax		/* next 4 columns */
	jmp	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jae	.L2_next
	movsd	(%r13,%rax,8), %xmm2
	mulsd	%xmm5, %xmm2
	addsd	(%r11,%rax,8), %xmm2
	movsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	addq	%rbp, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L2_row

	/* ---------------- Step 3: x[c] += z[c] ---------------------------- */
	xorl	%eax, %eax
.L3_vec:
	cmpq	%r15, %rax
	jae	.L3_tail
	vmovupd	(%r12,%rax,8), %ymm2
	vaddpd	(%r11,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax		/* next 4 columns */
	jmp	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jae	.L4_start
	movsd	(%r12,%rax,8), %xmm2
	addsd	(%r11,%rax,8), %xmm2
	movsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail

	/* ---------------- Step 4: w[i] += alpha * (A[i,:] . x) ------------ */
.L4_start:
	movq	%rsi, %r13
	xorl	%r14d, %r14d		/* r14 = i */
.L4_row:
	vpxor	%ymm4, %ymm4, %ymm4	/* 4-lane vector accumulator */
	vxorpd	%xmm5, %xmm5, %xmm5	/* scalar tail accumulator   */
	xorl	%eax, %eax
.L4_vec:
	cmpq	%r15, %rax
	jae	.L4_tail
	vmovupd	(%r13,%rax,8), %ymm2	/* A[i][j..j+3] */
	vmulpd	(%r11,%rax,8), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	addq	$4, %rax		/* next 4 columns */
	jmp	.L4_vec
.L4_tail:
	cmpq	%rdi, %rax
	jae	.L4_reduce
	movsd	(%r13,%rax,8), %xmm2
	mulsd	(%r11,%rax,8), %xmm2
	addsd	%xmm2, %xmm5
	incq	%rax
	jmp	.L4_tail
.L4_reduce:
	vextractf128	$1, %ymm4, %xmm3	/* high 128 lanes       */
	vaddpd	%xmm3, %xmm4, %xmm4	/* pairwise sum         */
	vhaddpd	%xmm4, %xmm4, %xmm4	/* vector dot in lane 0 */
	vaddsd	%xmm5, %xmm4, %xmm4	/* add scalar tail part */
	vmulsd	%xmm4, %xmm0, %xmm6	/* alpha * dot          */
	movsd	(%r10,%r14,8), %xmm7
	addsd	%xmm6, %xmm7
	movsd	%xmm7, (%r10,%r14,8)
	addq	%rbp, %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L4_row

	/* ---------------- Epilogue ---------------------------------------- */
	vzeroupper
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver
