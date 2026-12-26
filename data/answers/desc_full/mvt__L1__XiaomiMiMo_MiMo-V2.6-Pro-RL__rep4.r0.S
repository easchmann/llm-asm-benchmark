/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n+j] * y_1[j]        (row i of A dotted with y_1)
 *   x2[i] += sum_j A[j*n+i] * y_2[j]        (col i of A dotted with y_2)
 *
 * A is n x n row major.  Both parts stream through A sequentially:
 * part 1 is a row wise dot product, part 2 is a row wise rank-1 update of x2.
 *
 * SysV args: rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A
 */

	.text
	.p2align 4
	.globl	mvt
	.type	mvt,@function
mvt:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		/* r14 = n                 */
	movq	%rsi, %r12		/* r12 = x1                */
	movq	%rdx, %r13		/* r13 = x2                */
	movq	%rcx, %rbp		/* rbp = y_1               */
	movq	%r8,  %rbx		/* rbx = y_2               */
	movq	%r9,  %rsi		/* rsi = A (row pointer)   */

	testq	%r14, %r14
	jz	.Ldone

	movq	%r14, %r15
	shlq	$3, %r15		/* r15 = 8*n  (row stride) */
	movq	%r14, %rdi		/* rdi = rows left         */

	/* ---- part 1 : x1[i] += sum_j A[i][j] * y_1[j] ---- */
.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax
	movq	%r14, %r8
	shrq	$4, %r8
	testq	%r8, %r8
	je	.Lrow_fold

	.p2align 4
.Lrow_vec:
	vmovupd	  0(%rsi,%rax,8), %ymm4
	vmovupd	 32(%rsi,%rax,8), %ymm5
	vmovupd	 64(%rsi,%rax,8), %ymm6
	vmovupd	 96(%rsi,%rax,8), %ymm7
	vfmadd231pd	   (%rbp,%rax,8), %ymm4, %ymm0
	vfmadd231pd	  32(%rbp,%rax,8), %ymm5, %ymm1
	vfmadd231pd	  64(%rbp,%rax,8), %ymm6, %ymm2
	vfmadd231pd	  96(%rbp,%rax,8), %ymm7, %ymm3
	addq	$16, %rax
	decq	%r8
	jne	.Lrow_vec

.Lrow_fold:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	movq	%r14, %r8
	subq	%rax, %r8
	shrq	$2, %r8
	testq	%r8, %r8
	je	.Lrow_red
.Lrow_tail4:
	vmovupd		(%rsi,%rax,8), %ymm4
	vfmadd231pd	(%rbp,%rax,8), %ymm4, %ymm0
	addq	$4, %rax
	decq	%r8
	jne	.Lrow_tail4

.Lrow_red:
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* sum in lane 0 */

	cmpq	%rax, %r14
	jbe	.Lrow_store
.Lrow_tail1:
	vmovsd		(%rsi,%rax,8), %xmm4
	vfmadd231sd	(%rbp,%rax,8), %xmm4, %xmm0
	incq	%rax
	cmpq	%rax, %r14
	ja	.Lrow_tail1

.Lrow_store:
	vaddsd	(%r12), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12)
	addq	$8, %r12
	addq	%r15, %rsi
	decq	%rdi
	jne	.Lrow_loop

	/* ---- part 2 : x2[i] += sum_j A[j][i] * y_2[j] ---- */
	movq	%r9, %rsi		/* A row pointer           */
	xorl	%eax, %eax		/* j = 0                   */

	.p2align 4
.Lcol_loop:
	vmovsd		(%rbx,%rax,8), %xmm6	/* y_2[j]          */
	vbroadcastsd	(%rbx,%rax,8), %ymm5

	movq	%r13, %rdx		/* x2 pointer              */
	movq	%rsi, %rcx		/* A row pointer           */
	movq	%r14, %r8
	shrq	$4, %r8
	testq	%r8, %r8
	je	.Lcol_tail4_setup

	.p2align 4
.Lcol_vec:
	vmovupd	  0(%rdx), %ymm0
	vmovupd	 32(%rdx), %ymm1
	vmovupd	 64(%rdx), %ymm2
	vmovupd	 96(%rdx), %ymm3
	vfmadd231pd	   (%rcx), %ymm5, %ymm0
	vfmadd231pd	  32(%rcx), %ymm5, %ymm1
	vfmadd231pd	  64(%rcx), %ymm5, %ymm2
	vfmadd231pd	  96(%rcx), %ymm5, %ymm3
	vmovupd	%ymm0,	  0(%rdx)
	vmovupd	%ymm1,	 32(%rdx)
	vmovupd	%ymm2,	 64(%rdx)
	vmovupd	%ymm3,	 96(%rdx)
	addq	$128, %rdx
	addq	$128, %rcx
	decq	%r8
	jne	.Lcol_vec

.Lcol_tail4_setup:
	movq	%r14, %r8
	andq	$15, %r8
	shrq	$2, %r8
	testq	%r8, %r8
	je	.Lcol_tail1_setup
.Lcol_tail4:
	vmovupd		(%rdx), %ymm0
	vfmadd231pd	(%rcx), %ymm5, %ymm0
	vmovupd		%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %rcx
	decq	%r8
	jne	.Lcol_tail4

.Lcol_tail1_setup:
	movq	%r14, %r8
	andq	$3, %r8
	testq	%r8, %r8
	je	.Lcol_next
.Lcol_tail1:
	vmovsd		(%rdx), %xmm0
	vfmadd231sd	(%rcx), %xmm6, %xmm0
	vmovsd		%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%r8
	jne	.Lcol_tail1

.Lcol_next:
	incq	%rax
	addq	%r15, %rsi
	cmpq	%r14, %rax
	jb	.Lcol_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mvt, .-mvt
