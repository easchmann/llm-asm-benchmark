/* cholesky: in-place Cholesky (lower triangular) factorization
 *   long cholesky(long n, double *A)
 * A is n x n, row-major.  Returns 0 on success, j+1 if pivot j is not > 0.
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

	.text
	.globl	cholesky
	.type	cholesky,@function
cholesky:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		/* n                     */
	movq	%rsi, %r9		/* A                     */
	leaq	0(,%rdi,8), %r10	/* stride = n*8 bytes    */
	leaq	(%r10,%r10,2), %r15	/* 3*stride              */
	xorq	%r11, %r11		/* j = 0                 */
	movq	%r9, %r12		/* row_j = A             */

	testq	%r8, %r8
	jle	.Lok

/* ================= loop over columns j ================= */
.Ljloop:
	cmpq	%r8, %r11
	jge	.Lok

/* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	movq	%r11, %rcx		/* k count = j           */
	movq	%r12, %rdx		/* ptr = &A[j][0]        */
	subq	$8, %rcx
	jb	.Ldiag_mid
.Ldiag_loop8:
	vmovupd	(%rdx), %ymm2
	vmovupd	32(%rdx), %ymm3
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rdx
	subq	$8, %rcx
	jae	.Ldiag_loop8
.Ldiag_mid:
	addq	$8, %rcx		/* 0..7 remaining        */
	cmpq	$4, %rcx
	jb	.Ldiag_red
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rdx
	subq	$4, %rcx
.Ldiag_red:
	vaddpd		%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	testq	%rcx, %rcx
	jz	.Ldiag_done
.Ldiag_tail:
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ldiag_tail
.Ldiag_done:
	vmovsd	(%r12,%r11,8), %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2	/* d                     */
	vxorpd	%xmm3, %xmm3, %xmm3
	vcomisd	%xmm3, %xmm2		/* d ? 0.0               */
	ja	.Lpos
	leaq	1(%r11), %rax		/* return j+1            */
	vzeroupper
	jmp	.Lret
.Lpos:
	vsqrtsd	%xmm2, %xmm2, %xmm15	/* d = sqrt(d)           */
	vmovsd	%xmm15, (%r12,%r11,8)

/* ---- rows i = j+1 .. n-1 ---- */
	leaq	1(%r11), %r13		/* i                     */
	movq	%r13, %rax
	imulq	%r10, %rax
	addq	%r9, %rax
	movq	%rax, %r14		/* row_i = A + i*stride  */

.Liblk:
	movq	%r8, %rax
	subq	%r13, %rax		/* rows remaining        */
	cmpq	$4, %rax
	jb	.Lirem

/* ----- block of 4 rows ----- */
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	movq	%r11, %rcx		/* k count = j           */
	movq	%r12, %rdx		/* &A[j][0]              */
	movq	%r14, %rbx		/* &A[i][0]              */
	subq	$4, %rcx
	jb	.Lk4_red
.Lk4_loop:
	vmovupd	(%rdx), %ymm0
	vmovupd	(%rbx), %ymm8
	vmovupd	(%rbx,%r10), %ymm9
	vmovupd	(%rbx,%r10,2), %ymm10
	vmovupd	(%rbx,%r15), %ymm11
	vmulpd	%ymm0, %ymm8, %ymm8
	vmulpd	%ymm0, %ymm9, %ymm9
	vmulpd	%ymm0, %ymm10, %ymm10
	vmulpd	%ymm0, %ymm11, %ymm11
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm10, %ymm6, %ymm6
	vaddpd	%ymm11, %ymm7, %ymm7
	addq	$32, %rdx
	addq	$32, %rbx
	subq	$4, %rcx
	jae	.Lk4_loop
.Lk4_red:
	addq	$4, %rcx		/* 0..3 remaining        */
	vextractf128	$1, %ymm4, %xmm8
	vextractf128	$1, %ymm5, %xmm9
	vextractf128	$1, %ymm6, %xmm10
	vextractf128	$1, %ymm7, %xmm11
	vaddpd		%xmm8, %xmm4, %xmm4
	vaddpd		%xmm9, %xmm5, %xmm5
	vaddpd		%xmm10, %xmm6, %xmm6
	vaddpd		%xmm11, %xmm7, %xmm7
	vunpckhpd	%xmm4, %xmm4, %xmm8
	vunpckhpd	%xmm5, %xmm5, %xmm9
	vunpckhpd	%xmm6, %xmm6, %xmm10
	vunpckhpd	%xmm7, %xmm7, %xmm11
	vaddsd		%xmm8, %xmm4, %xmm4
	vaddsd		%xmm9, %xmm5, %xmm5
	vaddsd		%xmm10, %xmm6, %xmm6
	vaddsd		%xmm11, %xmm7, %xmm7
	testq	%rcx, %rcx
	jz	.Lk4_done
.Lk4_tail:
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rbx), %xmm8
	vmovsd	(%rbx,%r10), %xmm9
	vmovsd	(%rbx,%r10,2), %xmm10
	vmovsd	(%rbx,%r15), %xmm11
	vmulsd	%xmm0, %xmm8, %xmm8
	vmulsd	%xmm0, %xmm9, %xmm9
	vmulsd	%xmm0, %xmm10, %xmm10
	vmulsd	%xmm0, %xmm11, %xmm11
	vaddsd	%xmm8, %xmm4, %xmm4
	vaddsd	%xmm9, %xmm5, %xmm5
	vaddsd	%xmm10, %xmm6, %xmm6
	vaddsd	%xmm11, %xmm7, %xmm7
	addq	$8, %rdx
	addq	$8, %rbx
	decq	%rcx
	jnz	.Lk4_tail
.Lk4_done:
	vmovsd	(%r14,%r11,8), %xmm0
	vsubsd	%xmm4, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)

	leaq	(%r14,%r10), %rax
	vmovsd	(%rax,%r11,8), %xmm1
	vsubsd	%xmm5, %xmm1, %xmm1
	vdivsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%r11,8)

	leaq	(%r14,%r10,2), %rax
	vmovsd	(%rax,%r11,8), %xmm2
	vsubsd	%xmm6, %xmm2, %xmm2
	vdivsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%r11,8)

	leaq	(%r14,%r15), %rax
	vmovsd	(%rax,%r11,8), %xmm3
	vsubsd	%xmm7, %xmm3, %xmm3
	vdivsd	%xmm15, %xmm3, %xmm3
	vmovsd	%xmm3, (%rax,%r11,8)

	addq	$4, %r13
	leaq	(%r14,%r10,4), %r14
	jmp	.Liblk

/* ----- leftover single rows ----- */
.Lirem:
	testq	%rax, %rax
	jz	.Lnext_j
.Lrow1:
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	movq	%r11, %rcx
	movq	%r12, %rdx
	movq	%r14, %rbx
	subq	$8, %rcx
	jb	.Lk1_mid
.Lk1_loop8:
	vmovupd	(%rdx), %ymm0
	vmovupd	32(%rdx), %ymm1
	vmovupd	(%rbx), %ymm8
	vmovupd	32(%rbx), %ymm9
	vmulpd	%ymm0, %ymm8, %ymm8
	vmulpd	%ymm1, %ymm9, %ymm9
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5
	addq	$64, %rdx
	addq	$64, %rbx
	subq	$8, %rcx
	jae	.Lk1_loop8
.Lk1_mid:
	addq	$8, %rcx
	cmpq	$4, %rcx
	jb	.Lk1_red
	vmovupd	(%rdx), %ymm0
	vmovupd	(%rbx), %ymm8
	vmulpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	addq	$32, %rdx
	addq	$32, %rbx
	subq	$4, %rcx
.Lk1_red:
	vaddpd		%ymm5, %ymm4, %ymm4
	vextractf128	$1, %ymm4, %xmm8
	vaddpd		%xmm8, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm8
	vaddsd		%xmm8, %xmm4, %xmm4
	testq	%rcx, %rcx
	jz	.Lk1_done
.Lk1_tail:
	vmovsd	(%rdx), %xmm0
	vmovsd	(%rbx), %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	addq	$8, %rdx
	addq	$8, %rbx
	decq	%rcx
	jnz	.Lk1_tail
.Lk1_done:
	vmovsd	(%r14,%r11,8), %xmm0
	vsubsd	%xmm4, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)
	addq	%r10, %r14
	incq	%r13
	cmpq	%r8, %r13
	jl	.Lrow1

.Lnext_j:
	incq	%r11
	addq	%r10, %r12
	jmp	.Ljloop

.Lok:
	xorl	%eax, %eax
	vzeroupper
.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	cholesky,.-cholesky

	.section	.note.GNU-stack,"",@progbits
