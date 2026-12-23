# gemver kernel: x86-64 System V, GNU as, AT&T syntax
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# System V: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# stack args at entry: w=0(%rsp), x=8(%rsp), y=16(%rsp), z=24(%rsp)

	.text
	.globl	gemver
	.p2align	4, 0x90
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	movsd	%xmm0, -48(%rbp)	# alpha
	movsd	%xmm1, -56(%rbp)	# beta

	movq	16(%rbp), %r12		# w
	movq	24(%rbp), %r13		# x
	movq	32(%rbp), %r14		# y
	movq	40(%rbp), %r15		# z

	# Register map:
	#   n   = %rdi      A  = %rsi
	#   u1  = %rdx      v1 = %rcx
	#   u2  = %r8       v2 = %r9
	#   w   = %r12      x  = %r13
	#   y   = %r14      z  = %r15

	xorq	%r10, %r10

.Lp1_i:
	cmpq	%rdi, %r10
	jae	.Lp1_done

	movsd	(%rdx,%r10,8), %xmm8
	movsd	(%r8, %r10,8), %xmm9

	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11

	xorq	%rbx, %rbx

.Lp1_j:
	movq	%rdi, %rax
	subq	%rbx, %rax
	jz	.Lp1_row_end

	cmpq	$4, %rax
	jb	.Lp1_tail

	vbroadcastsd	%xmm8, %ymm2
	vbroadcastsd	%xmm9, %ymm3
	vmovupd	(%rcx,%rbx,8), %ymm4
	vmovupd	(%r9, %rbx,8), %ymm5
	vmulpd	%ymm2, %ymm4, %ymm6
	vmulpd	%ymm3, %ymm5, %ymm7
	vaddpd	%ymm6, %ymm7, %ymm6
	vaddpd	(%r11,%rbx,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rbx,8)

	addq	$4, %rbx

	movq	%rdi, %rax
	subq	%rbx, %rax
	cmpq	$4, %rax
	jae	.Lp1_j

	testq	%rax, %rax
	jz	.Lp1_row_end
	jmp	.Lp1_tail

.Lp1_tail:
	movsd	(%rcx,%rbx,8), %xmm2
	movsd	(%r9, %rbx,8), %xmm3
	mulsd	%xmm8, %xmm2
	mulsd	%xmm9, %xmm3
	addsd	%xmm3, %xmm2
	addsd	(%r11,%rbx,8), %xmm2
	movsd	%xmm2, (%r11,%rbx,8)

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lp1_tail

.Lp1_row_end:
	incq	%r10
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper

	# PART 2
	movsd	-56(%rbp), %xmm7
	xorq	%r10, %r10
.Lp2_i:
	cmpq	%rdi, %r10
	jae	.Lp2_done

	xorpd	%xmm0, %xmm0
	xorq	%r11, %r11

.Lp2_j:
	cmpq	%rdi, %r11
	jae	.Lp2_acc

	movq	%r11, %rax
	imulq	%rdi, %rax
	addq	%r10, %rax

	movsd	(%rsi,%rax,8), %xmm1
	mulsd	(%r14,%r11,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.Lp2_j

.Lp2_acc:
	mulsd	%xmm7, %xmm0
	addsd	(%r13,%r10,8), %xmm0
	movsd	%xmm0, (%r13,%r10,8)

	incq	%r10
	jmp	.Lp2_i

.Lp2_done:

	# PART 3
	xorq	%r10, %r10
.Lp3:
	cmpq	%rdi, %r10
	jae	.Lp3_done

	movsd	(%r13,%r10,8), %xmm0
	addsd	(%r15,%r10,8), %xmm0
	movsd	%xmm0, (%r13,%r10,8)

	incq	%r10
	jmp	.Lp3

.Lp3_done:

	# PART 4
	movsd	-48(%rbp), %xmm7
	xorq	%r10, %r10

.Lp4_i:
	cmpq	%rdi, %r10
	jae	.Lp4_done

	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11

	xorpd	%xmm0, %xmm0
	xorq	%rbx, %rbx

.Lp4_j:
	movq	%rdi, %rax
	subq	%rbx, %rax
	jz	.Lp4_acc

	cmpq	$4, %rax
	jb	.Lp4_tail

	vmovupd	(%r11,%rbx,8), %ymm2
	vmovupd	(%r13,%rbx,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vhaddpd	%ymm4, %ymm4, %ymm5
	vextractf128	$1, %ymm5, %xmm6
	addpd	%xmm6, %xmm5
	addsd	%xmm5, %xmm0

	addq	$4, %rbx

	movq	%rdi, %rax
	subq	%rbx, %rax
	cmpq	$4, %rax
	jae	.Lp4_j

	testq	%rax, %rax
	jz	.Lp4_acc
	jmp	.Lp4_tail

.Lp4_tail:
	movsd	(%r11,%rbx,8), %xmm1
	mulsd	(%r13,%rbx,8), %xmm1
	addsd	%xmm1, %xmm0

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lp4_tail

.Lp4_acc:
	mulsd	%xmm7, %xmm0
	addsd	(%r12,%r10,8), %xmm0
	movsd	%xmm0, (%r12,%r10,8)

	incq	%r10
	jmp	.Lp4_i

.Lp4_done:
	vzeroupper

	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack, "", @progbits
