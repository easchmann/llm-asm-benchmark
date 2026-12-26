/* cholesky: in-place Cholesky factorization (lower triangular, row-major)
 *
 *   long cholesky(long n, double *A)
 *
 *   rdi = n, rsi = A, result in rax
 *
 * Register usage inside the routine:
 *   rbp = n              rbx = j            rdx = 8*j
 *   r8  = 8*n (stride)   r9  = A + j*stride (row j)
 *   r10 = i              r11 = A + i*stride (first row of current block)
 *   r12..r15 = row pointers of the 4-row block
 *   rcx = byte offset into k    rax = scratch / return value
 *   xmm15 = d = sqrt(diagonal)
 */
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		/* n            */
	movq	%rdi, %r8
	shlq	$3, %r8			/* stride = 8*n */
	xorl	%ebx, %ebx		/* j = 0        */
	xorl	%edx, %edx		/* 8*j = 0      */
	movq	%rsi, %r9		/* pj = A       */

/* ================= outer loop over j ================= */
.Ljloop:
/* ---------- d = A[j][j] - sum_{k<j} A[j][k]^2 ---------- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%ecx, %ecx
	movq	%rdx, %rax
	subq	$64, %rax		/* rax = 8*j - 64 */
	js	.Ldg_red
.Ldg_l8:
	vmovupd	(%r9,%rcx), %ymm2
	vmovupd	32(%r9,%rcx), %ymm3
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rcx
	cmpq	%rax, %rcx
	jbe	.Ldg_l8
.Ldg_red:
	vaddpd	%ymm1, %ymm0, %ymm0
	movq	%rdx, %rax
	subq	$32, %rax
	js	.Ldg_h
	cmpq	%rax, %rcx
	ja	.Ldg_h
	vmovupd	(%r9,%rcx), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rcx
.Ldg_h:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
.Ldg_sc:
	cmpq	%rdx, %rcx
	jae	.Ldg_fin
	vmovsd	(%r9,%rcx), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rcx
	jmp	.Ldg_sc
.Ldg_fin:
	vmovsd	(%r9,%rdx), %xmm1	/* A[j][j]     */
	vsubsd	%xmm0, %xmm1, %xmm1	/* d           */
	vxorpd	%xmm2, %xmm2, %xmm2
	vcomisd	%xmm2, %xmm1		/* d ? 0.0     */
	ja	.Ldg_ok			/* false also when unordered */
	leaq	1(%rbx), %rax		/* return j+1  */
	jmp	.Lret
.Ldg_ok:
	vsqrtsd	%xmm1, %xmm1, %xmm15
	vmovsd	%xmm15, (%r9,%rdx)

/* ---------- column update: i = j+1 .. n-1 ---------- */
	leaq	1(%rbx), %r10		/* i  */
	leaq	(%r9,%r8), %r11		/* pi */

.Li4:
	movq	%rbp, %rax
	subq	%r10, %rax		/* rows left */
	cmpq	$4, %rax
	jl	.Li1

	movq	%r11, %r12
	leaq	(%r11,%r8), %r13
	leaq	(%r13,%r8), %r14
	leaq	(%r14,%r8), %r15

	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7

	xorl	%ecx, %ecx
	movq	%rdx, %rax
	subq	$64, %rax
	js	.Lk4_red
.Lk4_l8:
	vmovupd	(%r9,%rcx), %ymm8
	vmovupd	32(%r9,%rcx), %ymm9

	vmulpd	(%r12,%rcx), %ymm8, %ymm10
	vmulpd	32(%r12,%rcx), %ymm9, %ymm11
	vaddpd	%ymm10, %ymm0, %ymm0
	vaddpd	%ymm11, %ymm4, %ymm4

	vmulpd	(%r13,%rcx), %ymm8, %ymm12
	vmulpd	32(%r13,%rcx), %ymm9, %ymm13
	vaddpd	%ymm12, %ymm1, %ymm1
	vaddpd	%ymm13, %ymm5, %ymm5

	vmulpd	(%r14,%rcx), %ymm8, %ymm10
	vmulpd	32(%r14,%rcx), %ymm9, %ymm11
	vaddpd	%ymm10, %ymm2, %ymm2
	vaddpd	%ymm11, %ymm6, %ymm6

	vmulpd	(%r15,%rcx), %ymm8, %ymm12
	vmulpd	32(%r15,%rcx), %ymm9, %ymm13
	vaddpd	%ymm12, %ymm3, %ymm3
	vaddpd	%ymm13, %ymm7, %ymm7

	addq	$64, %rcx
	cmpq	%rax, %rcx
	jbe	.Lk4_l8
.Lk4_red:
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	movq	%rdx, %rax
	subq	$32, %rax
	js	.Lk4_h
	cmpq	%rax, %rcx
	ja	.Lk4_h
	vmovupd	(%r9,%rcx), %ymm8
	vmulpd	(%r12,%rcx), %ymm8, %ymm10
	vmulpd	(%r13,%rcx), %ymm8, %ymm11
	vmulpd	(%r14,%rcx), %ymm8, %ymm12
	vmulpd	(%r15,%rcx), %ymm8, %ymm13
	vaddpd	%ymm10, %ymm0, %ymm0
	vaddpd	%ymm11, %ymm1, %ymm1
	vaddpd	%ymm12, %ymm2, %ymm2
	vaddpd	%ymm13, %ymm3, %ymm3
	addq	$32, %rcx
.Lk4_h:
	vextractf128 $1, %ymm0, %xmm8
	vaddpd	%xmm8, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vextractf128 $1, %ymm1, %xmm8
	vaddpd	%xmm8, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vextractf128 $1, %ymm2, %xmm8
	vaddpd	%xmm8, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vextractf128 $1, %ymm3, %xmm8
	vaddpd	%xmm8, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3
.Lk4_sc:
	cmpq	%rdx, %rcx
	jae	.Lk4_fin
	vmovsd	(%r9,%rcx), %xmm8
	vmulsd	(%r12,%rcx), %xmm8, %xmm10
	vmulsd	(%r13,%rcx), %xmm8, %xmm11
	vmulsd	(%r14,%rcx), %xmm8, %xmm12
	vmulsd	(%r15,%rcx), %xmm8, %xmm13
	vaddsd	%xmm10, %xmm0, %xmm0
	vaddsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm13, %xmm3, %xmm3
	addq	$8, %rcx
	jmp	.Lk4_sc
.Lk4_fin:
	vmovsd	(%r12,%rdx), %xmm8
	vmovsd	(%r13,%rdx), %xmm9
	vmovsd	(%r14,%rdx), %xmm10
	vmovsd	(%r15,%rdx), %xmm11
	vsubsd	%xmm0, %xmm8, %xmm8
	vsubsd	%xmm1, %xmm9, %xmm9
	vsubsd	%xmm2, %xmm10, %xmm10
	vsubsd	%xmm3, %xmm11, %xmm11
	vdivsd	%xmm15, %xmm8, %xmm8
	vdivsd	%xmm15, %xmm9, %xmm9
	vdivsd	%xmm15, %xmm10, %xmm10
	vdivsd	%xmm15, %xmm11, %xmm11
	vmovsd	%xmm8, (%r12,%rdx)
	vmovsd	%xmm9, (%r13,%rdx)
	vmovsd	%xmm10, (%r14,%rdx)
	vmovsd	%xmm11, (%r15,%rdx)

	leaq	(%r15,%r8), %r11
	addq	$4, %r10
	jmp	.Li4

/* ---------- remaining single rows ---------- */
.Li1:
	cmpq	%rbp, %r10
	jge	.Linext
	movq	%r11, %r12

	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	xorl	%ecx, %ecx
	movq	%rdx, %rax
	subq	$64, %rax
	js	.Lr1_red
.Lr1_l8:
	vmovupd	(%r9,%rcx), %ymm8
	vmovupd	32(%r9,%rcx), %ymm9
	vmulpd	(%r12,%rcx), %ymm8, %ymm10
	vmulpd	32(%r12,%rcx), %ymm9, %ymm11
	vaddpd	%ymm10, %ymm0, %ymm0
	vaddpd	%ymm11, %ymm1, %ymm1
	addq	$64, %rcx
	cmpq	%rax, %rcx
	jbe	.Lr1_l8
.Lr1_red:
	vaddpd	%ymm1, %ymm0, %ymm0
	movq	%rdx, %rax
	subq	$32, %rax
	js	.Lr1_h
	cmpq	%rax, %rcx
	ja	.Lr1_h
	vmovupd	(%r9,%rcx), %ymm8
	vmulpd	(%r12,%rcx), %ymm8, %ymm10
	vaddpd	%ymm10, %ymm0, %ymm0
	addq	$32, %rcx
.Lr1_h:
	vextractf128 $1, %ymm0, %xmm8
	vaddpd	%xmm8, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
.Lr1_sc:
	cmpq	%rdx, %rcx
	jae	.Lr1_fin
	vmovsd	(%r9,%rcx), %xmm8
	vmulsd	(%r12,%rcx), %xmm8, %xmm10
	vaddsd	%xmm10, %xmm0, %xmm0
	addq	$8, %rcx
	jmp	.Lr1_sc
.Lr1_fin:
	vmovsd	(%r12,%rdx), %xmm8
	vsubsd	%xmm0, %xmm8, %xmm8
	vdivsd	%xmm15, %xmm8, %xmm8
	vmovsd	%xmm8, (%r12,%rdx)

	addq	%r8, %r11
	incq	%r10
	jmp	.Li1

.Linext:
	incq	%rbx
	addq	$8, %rdx
	addq	%r8, %r9
	cmpq	%rbp, %rbx
	jl	.Ljloop

	xorl	%eax, %eax
.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
