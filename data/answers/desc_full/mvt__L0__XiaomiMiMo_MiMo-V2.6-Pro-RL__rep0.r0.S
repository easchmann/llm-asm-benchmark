/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]     (row i of A is contiguous)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]     (column i of A)
 *
 * x86-64 System V arguments:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Loop 1: vectorised dot product along a matrix row (4 accumulators).
 * Loop 2: rewritten as "x2 += y_2[j] * row_j", so that all memory
 *         references are consecutive, and vectorised along the row.
 *         The strided column access A[j*n+i] is thereby eliminated.
 */
	.text
	.globl	mvt
	.type	mvt, @function
	.p2align 4
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rdi,8), %r14		/* r14 = n*8 : bytes per row          */

	/* ============ first loop: x1[i] += sum_j A[i*n+j]*y_1[j] ============ */
	movq	%r9, %r12		/* r12 = &A[i*n]  (current row)       */
	xorl	%r15d, %r15d		/* i = 0                              */

	.p2align 4
.L_i_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	/* 4 vector accumulators              */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm8, %ymm8, %ymm8	/* scalar accumulator for the tail    */
	xorq	%r13, %r13		/* byte offset of j inside the row    */

	movq	%rdi, %rbx
	shrq	$4, %rbx		/* n/16                               */
	je	.L_i_rem4
	.p2align 4
.L_i_vec16:
	vmovupd	(%r12,%r13), %ymm1
	vmovupd	32(%r12,%r13), %ymm3
	vmovupd	64(%r12,%r13), %ymm5
	vmovupd	96(%r12,%r13), %ymm7
	vmulpd	(%rcx,%r13), %ymm1, %ymm1
	vmulpd	32(%rcx,%r13), %ymm3, %ymm3
	vmulpd	64(%rcx,%r13), %ymm5, %ymm5
	vmulpd	96(%rcx,%r13), %ymm7, %ymm7
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm6, %ymm6
	addq	$128, %r13
	decq	%rbx
	jnz	.L_i_vec16

.L_i_rem4:
	movq	%rdi, %rbx
	andq	$15, %rbx
	shrq	$2, %rbx		/* (n%16)/4                           */
	je	.L_i_rem1
	.p2align 4
.L_i_vec4:
	vmovupd	(%r12,%r13), %ymm1
	vmulpd	(%rcx,%r13), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r13
	decq	%rbx
	jnz	.L_i_vec4

.L_i_rem1:
	movq	%rdi, %rbx
	andq	$3, %rbx		/* n%4                                */
	je	.L_i_reduce
	.p2align 4
.L_i_scal:
	vmovsd	(%r12,%r13), %xmm1
	vmulsd	(%rcx,%r13), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8
	addq	$8, %r13
	decq	%rbx
	jnz	.L_i_scal

.L_i_reduce:				/* horizontal sum of the accumulators  */
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm8, %xmm0, %xmm0
	vaddsd	(%rsi), %xmm0, %xmm0	/* add to the existing x1[i]          */
	vmovsd	%xmm0, (%rsi)

	addq	$8, %rsi		/* next x1 element                    */
	addq	%r14, %r12		/* next matrix row                    */
	incq	%r15
	cmpq	%rdi, %r15
	jb	.L_i_loop

	/* ======== second loop: x2[i] += sum_j A[j*n+i]*y_2[j] ========= */
	/*  ==  for each row j:  x2 += y_2[j] * A[j*n .. j*n+n-1]        */
	movq	%rdi, %r10
	shrq	$2, %r10		/* r10 = n/4                          */
	movq	%rdi, %r11
	andq	$3, %r11		/* r11 = n%4                          */
	movq	%r8, %r13		/* r13 = &y_2[j]                      */
	movq	%r9, %r12		/* r12 = &A[j*n]                      */
	xorl	%r15d, %r15d		/* j = 0                              */

	.p2align 4
.L_j_loop:
	vbroadcastsd (%r13), %ymm8	/* ymm8 = y_2[j]                      */
	xorq	%rax, %rax		/* byte offset inside the row         */
	movq	%r10, %rbx
	testq	%rbx, %rbx
	je	.L_j_tail
	.p2align 4
.L_j_vec:
	vmovupd	(%rdx,%rax), %ymm0
	vmovupd	(%r12,%rax), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax)
	addq	$32, %rax
	decq	%rbx
	jnz	.L_j_vec

.L_j_tail:
	movq	%r11, %rbx
	testq	%rbx, %rbx
	je	.L_j_next
	.p2align 4
.L_j_scal:
	vmovsd	(%rdx,%rax), %xmm0
	vmulsd	(%r12,%rax), %xmm8, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax)
	addq	$8, %rax
	decq	%rbx
	jnz	.L_j_scal

.L_j_next:
	addq	$8, %r13
	addq	%r14, %r12
	incq	%r15
	cmpq	%rdi, %r15
	jb	.L_j_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
