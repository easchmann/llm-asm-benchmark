	.section .text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	subq	$8, %rsp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r9,  %r11		# r11 = A

	movq	$0, %rax		# rax = i

	cmpq	%r12, %rax
	jge	.Ldone

.Louter:
	# rax = i
	# Compute i*n*8 for A row offset
	movq	%r12, %rcx
	imulq	%rax, %rcx		# rcx = i*n
	sall	$3, %rcx		# rcx = i*n*8

	movq	%r11, %rdi		# rdi = A + i*n*8
	addq	%rcx, %rdi

	movq	%r15, %rsi		# rsi = y_1
	movq	%rbx, %r8		# r8 = y_2
	movq	%r12, %r9		# r9 = n (remaining j)

	vzeroall
	movdqu	.Lc_idx(%rip), %ymm0	# ymm0 = [0,1,...,7] as 64-bit ints

.Linner_vec:
	cmpq	$8, %r9
	jb	.Linner_scalar

	# x1: A[i*n+j..j+7] * y1[j..j+7]
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	# x2: gather A column i, rows j..j+7
	movq	%r12, %r10
	subq	%r9, %r10		# r10 = j

	# base = j*n + i
	movq	%r10, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx		# rdx = j*n + i

	# stride = n*8
	movq	%r12, %rcx
	sall	$3, %rcx		# rcx = n*8

	# indices = [0,1,...,7]*stride + base*8
	vpbroadcastq	%rcx, %ymm1
	vpmulq	%ymm0, %ymm1, %ymm1	# ymm1 = [0, stride, 2*stride, ...]
	sall	$3, %rdx
	vpbroadcastq	%rdx, %ymm2
	vaddq	%ymm2, %ymm1, %ymm1

	vgatherqpd	(%r11), %ymm1, %ymm3
	vmovupd	(%r8), %ymm5
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm6, %ymm6

	addq	$64, %rdi
	addq	$64, %rsi
	addq	$64, %r8
	subq	$8, %r9
	jmp	.Linner_vec

.Linner_scalar:
	vxorpd	%xmm7, %xmm7, %xmm7		# x1 rem accum
	vxorpd	%xmm8, %xmm8, %xmm8		# x2 rem accum

	movq	%r12, %r10
	subq	%r9, %r10		# r10 = j

	cmpq	$0, %r9
	jle	.Lreduce

.Lscalar:
	movq	%r10, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx		# rdx = i*n + j
	sall	$3, %rdx
	vmovsd	(%r11,%rdx), %xmm9

	movq	%r10, %rcx
	sall	$3, %rcx		# rcx = j*8
	vmovsd	(%r15,%rcx), %xmm10
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7

	movq	%r10, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx		# rdx = j*n + i
	sall	$3, %rdx
	vmovsd	(%r11,%rdx), %xmm9
	vmovsd	(%rbx,%rcx), %xmm10
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8

	incq	%r10
	decq	%r9
	cmpq	$0, %r9
	jne	.Lscalar

.Lreduce:
	# Reduce ymm4
	vextractf128	$1, %ymm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	vshufpd	$0x1, %xmm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	vshufpd	$0x1, %xmm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	vaddsd	%xmm7, %xmm4, %xmm4

	# Update x1[i]
	movq	%rax, %rdx
	sall	$3, %rdx
	vmovsd	(%r13,%rdx), %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, (%r13,%rdx)

	# Reduce ymm6
	vextractf128	$1, %ymm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vshufpd	$0x1, %xmm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vshufpd	$0x1, %xmm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm8, %xmm6, %xmm6

	# Update x2[i]
	movq	%rax, %rdx
	sall	$3, %rdx
	vmovsd	(%r14,%rdx), %xmm9
	vaddsd	%xmm6, %xmm9, %xmm9
	vmovsd	%xmm9, (%r14,%rdx)

	# Next i
	incq	%rax
	cmpq	%r12, %rax
	jl	.Louter

.Ldone:
	vzeroall
	addq	$8, %rsp
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.align 32
.Lc_idx:
	.quad	0, 1, 2, 3, 4, 5, 6, 7

	.section .note.GNU-stack, "", @progbits
