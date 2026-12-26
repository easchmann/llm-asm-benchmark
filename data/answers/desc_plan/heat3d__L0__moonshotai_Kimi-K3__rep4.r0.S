	.text
	.p2align	4
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/*
	 * rdi = tsteps
	 * rsi = n
	 * rdx = A
	 * rcx = B
	 */

	/* rbx = 8*n */
	movq	%rsi, %rbx
	salq	$3, %rbx

	/* rbp = -8*n */
	movq	%rbx, %rbp
	negq	%rbp

	/* r14 = 8*n*n */
	movq	%rsi, %rax
	imulq	%rsi, %rax
	salq	$3, %rax
	movq	%rax, %r14

	/* r15 = -8*n*n */
	movq	%rax, %r15
	negq	%r15

	/* rsi = interior extent n-2 */
	subq	$2, %rsi

	testq	%rsi, %rsi
	jle	.Ldone
	testq	%rdi, %rdi
	jle	.Ldone

	vmovupd	.LC_TWO(%rip), %ymm14
	vmovupd	.LC_EIGHTH(%rip), %ymm15

	.align	16
.Ltime_loop:
	/*
	 * First pass: B(i,j,k) from A.
	 */
	leaq	(%rdx,%r14,1), %r8
	leaq	(%rcx,%r14,1), %r9
	movq	%rsi, %rax

	.align	16
.LB_i_loop:
	leaq	8(%r8,%rbx,1), %r12
	leaq	8(%r9,%rbx,1), %r13
	movq	%rsi, %r11

	.align	16
.LB_j_loop:
	movq	%rsi, %r10
	cmpq	$4, %r10
	jb	.LB_scalar

	.align	16
.LB_vector:
	vmovupd	(%r12), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm1

	vmovupd	(%r12,%r14,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm3
	vmovupd	(%r12,%r15,1), %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3

	vmovupd	(%r12,%rbx,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm4
	vmovupd	(%r12,%rbp,1), %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	vmovupd	8(%r12), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm5
	vmovupd	-8(%r12), %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm0, %ymm3, %ymm3

	vmovupd	%ymm3, (%r13)

	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.LB_vector

.LB_scalar:
	testq	%r10, %r10
	je	.LB_row_done

	.align	16
.LB_scalar_loop:
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm1

	vmovsd	(%r12,%r14,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm3
	vmovsd	(%r12,%r15,1), %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3

	vmovsd	(%r12,%rbx,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm4
	vmovsd	(%r12,%rbp,1), %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	vmovsd	8(%r12), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm5
	vmovsd	-8(%r12), %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm0, %xmm3, %xmm3

	vmovsd	%xmm3, (%r13)

	addq	$8, %r12
	addq	$8, %r13
	subq	$1, %r10
	jne	.LB_scalar_loop

.LB_row_done:
	/*
	 * The pointers have advanced by 8*(n-2) bytes along k.
	 * From (i,j,n-1) to (i,j+1,1), the delta is 16 bytes.
	 */
	addq	$16, %r12
	addq	$16, %r13
	subq	$1, %r11
	jne	.LB_j_loop

	addq	%r14, %r8
	addq	%r14, %r9
	subq	$1, %rax
	jne	.LB_i_loop

	/*
	 * Second pass: A(i,j,k) from B.
	 */
	leaq	(%rcx,%r14,1), %r8
	leaq	(%rdx,%r14,1), %r9
	movq	%rsi, %rax

	.align	16
.LA_i_loop:
	leaq	8(%r8,%rbx,1), %r12
	leaq	8(%r9,%rbx,1), %r13
	movq	%rsi, %r11

	.align	16
.LA_j_loop:
	movq	%rsi, %r10
	cmpq	$4, %r10
	jb	.LA_scalar

	.align	16
.LA_vector:
	vmovupd	(%r12), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm1

	vmovupd	(%r12,%r14,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm3
	vmovupd	(%r12,%r15,1), %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3

	vmovupd	(%r12,%rbx,1), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm4
	vmovupd	(%r12,%rbp,1), %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	vmovupd	8(%r12), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm5
	vmovupd	-8(%r12), %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm0, %ymm3, %ymm3

	vmovupd	%ymm3, (%r13)

	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.LA_vector

.LA_scalar:
	testq	%r10, %r10
	je	.LA_row_done

	.align	16
.LA_scalar_loop:
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm1

	vmovsd	(%r12,%r14,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm3
	vmovsd	(%r12,%r15,1), %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3

	vmovsd	(%r12,%rbx,1), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm4
	vmovsd	(%r12,%rbp,1), %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	vmovsd	8(%r12), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm5
	vmovsd	-8(%r12), %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm0, %xmm3, %xmm3

	vmovsd	%xmm3, (%r13)

	addq	$8, %r12
	addq	$8, %r13
	subq	$1, %r10
	jne	.LA_scalar_loop

.LA_row_done:
	addq	$16, %r12
	addq	$16, %r13
	subq	$1, %r11
	jne	.LA_j_loop

	addq	%r14, %r8
	addq	%r14, %r9
	subq	$1, %rax
	jne	.LA_i_loop

	subq	$1, %rdi
	jne	.Ltime_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata,"a",@progbits
	.p2align	5
.LC_TWO:
	.double	2.0, 2.0, 2.0, 2.0
.LC_EIGHTH:
	.double	0.125, 0.125, 0.125, 0.125

	.section	.note.GNU-stack,"",@progbits
