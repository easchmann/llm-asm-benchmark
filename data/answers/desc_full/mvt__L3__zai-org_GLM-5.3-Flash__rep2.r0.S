# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# GNU as, AT&T syntax, System V AMD64.
# Uses AVX/AVX2 (no FMA3, no AVX-512).
#
# Register plan (callee-saved):
#   rbp = n, rbx = A, r12 = x2, r13 = x1, r14 = y_1, r15 = y_2
#   r11 = n*8 (row stride of A in bytes)
	.text
	.globl mvt
	.type	mvt, @function
mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %rbp			# n
	movq	%r9,  %rbx			# A
	movq	%rdx, %r12			# x2
	movq	%rsi, %r13			# x1
	movq	%rcx, %r14			# y_1
	movq	%r8,  %r15			# y_2
	movq	%rdi, %r11
	shlq	$3, %r11			# row stride of A in bytes

# ================= Part 1: x1[i] += A[i,:] . y_1 =================
# Per row: vector dot product, 4 accumulators, unrolled by 16 doubles.
	xorq	%r10, %r10			# i = 0
.Lp1outer:
	movq	%r10, %rax
	imulq	%rbp, %rax
	leaq	(%rbx,%rax,8), %r9		# walking pointer into row i of A
	movq	%r14, %rsi			# walking pointer into y_1

	vxorpd	%xmm5, %xmm5, %xmm5		# scalar accumulator (tail)
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rbp, %rcx
	shrq	$4, %rcx
	je	.Lp1tail
.Lp1v16:
	vmovupd	(%r9), %ymm6
	vmulpd	(%rsi), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmovupd	32(%r9), %ymm6
	vmulpd	32(%rsi), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmovupd	64(%r9), %ymm6
	vmulpd	64(%rsi), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%r9), %ymm6
	vmulpd	96(%rsi), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$128, %r9
	addq	$128, %rsi
	decq	%rcx
	jne	.Lp1v16
.Lp1tail:
	movq	%rbp, %rax
	andl	$15, %eax
	je	.Lp1horiz
	movq	%rax, %rdi
	andl	$3, %eax
	shrq	$2, %rdi
	je	.Lp1s0
.Lp1tv:
	vmovupd	(%r9), %ymm6
	vmulpd	(%rsi), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$32, %r9
	addq	$32, %rsi
	decq	%rdi
	jne	.Lp1tv
.Lp1s0:
	testl	%eax, %eax
	je	.Lp1horiz
.Lp1ts:
	vmovsd	(%r9), %xmm7
	vmulsd	(%rsi), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	addq	$8, %r9
	addq	$8, %rsi
	decl	%eax
	jne	.Lp1ts
.Lp1horiz:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vperm2f128 $0x01, %ymm0, %ymm0, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	vhaddpd	%ymm0, %ymm0, %ymm0		# all lanes = total sum
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	(%r13), %xmm6
	vaddsd	%xmm0, %xmm6, %xmm6
	vmovsd	%xmm6, (%r13)
	addq	$8, %r13
	incq	%r10
	cmpq	%rbp, %r10
	jb	.Lp1outer

# ================= Part 2: x2[i] += sum_j A[j*n + i] * y_2[j] =================
# Column-block register accumulation.  Blocks of 32 columns (8 ymm accumulators);
# for each row j, y_2[j] is broadcast and multiplied onto the block of A.
# The tail (< 32 columns) uses a load-modify-store version.
	movq	%rbx, %r10			# r10 = A + (columns already done)
	movq	%rbp, %r9			# remaining columns
.Lp2full:
	cmpq	$32, %r9
	jb	.Lp2tail
	vmovupd	(%r12), %ymm0
	vmovupd	32(%r12), %ymm1
	vmovupd	64(%r12), %ymm2
	vmovupd	96(%r12), %ymm3
	vmovupd	128(%r12), %ymm4
	vmovupd	160(%r12), %ymm5
	vmovupd	192(%r12), %ymm6
	vmovupd	224(%r12), %ymm7
	movq	%r15, %rax			# walking y_2
	movq	%r10, %rsi			# walking A rows
	movq	%rbp, %rcx			# j counter
.Lp2fj:
	vmovsd	(%rax), %xmm8
	vbroadcastsd %xmm8, %ymm8
	vmovupd	(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm0, %ymm0
	vmovupd	32(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmovupd	64(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm2, %ymm2
	vmovupd	96(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm3, %ymm3
	vmovupd	128(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm4, %ymm4
	vmovupd	160(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	vmovupd	192(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm6, %ymm6
	vmovupd	224(%rsi), %ymm9
	vmulpd	%ymm8, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm7, %ymm7
	addq	%r11, %rsi
	addq	$8, %rax
	decq	%rcx
	jne	.Lp2fj
	vmovupd	%ymm0, (%r12)
	vmovupd	%ymm1, 32(%r12)
	vmovupd	%ymm2, 64(%r12)
	vmovupd	%ymm3, 96(%r12)
	vmovupd	%ymm4, 128(%r12)
	vmovupd	%ymm5, 160(%r12)
	vmovupd	%ymm6, 192(%r12)
	vmovupd	%ymm7, 224(%r12)
	addq	$256, %r10
	addq	$256, %r12
	subq	$32, %r9
	jmp	.Lp2full
.Lp2tail:
	testq	%r9, %r9
	je	.Lp2end
	movq	%r15, %rax			# walking y_2
	movq	%r10, %rsi			# walking A rows
	movq	%rbp, %rcx			# j counter
.Lp2tj:
	vmovsd	(%rax), %xmm8
	vbroadcastsd %xmm8, %ymm8
	movl	%r9d, %edx
	shrl	$2, %edx			# number of full 4-double chunks (0..7)
	movq	%r12, %rdi			# walking x2
	movq	%rsi, %r8			# walking A row
	testl	%edx, %edx
	je	.Lp2ts
.Lp2tv:
	vmovupd	(%r8), %ymm10
	vmulpd	%ymm8, %ymm10, %ymm10
	vmovupd	(%rdi), %ymm9
	vaddpd	%ymm10, %ymm9, %ymm9
	vmovupd	%ymm9, (%rdi)
	addq	$32, %rdi
	addq	$32, %r8
	decl	%edx
	jne	.Lp2tv
.Lp2ts:
	movl	%r9d, %edx
	andl	$3, %edx
	je	.Lp2tn
	vmovsd	(%rax), %xmm9			# y_2[j]
.Lp2tsl:
	vmovsd	(%rdi), %xmm10
	vmovsd	(%r8), %xmm11
	vmulsd	%xmm9, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmovsd	%xmm10, (%rdi)
	addq	$8, %rdi
	addq	$8, %r8
	decl	%edx
	jne	.Lp2tsl
.Lp2tn:
	addq	%r11, %rsi
	addq	$8, %rax
	decq	%rcx
	jne	.Lp2tj
.Lp2end:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
