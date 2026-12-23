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
	# Compute i*n for A row offset
	movq	%r12, %rcx
	imulq	%rax, %rcx		# rcx = i*n
	salq	$3, %rcx		# rcx = i*n*8

	movq	%r11, %rdi		# rdi = A + i*n*8
	addq	%rcx, %rdi

	movq	%r15, %rsi		# rsi = y_1
	movq	%rbx, %r8		# r8 = y_2
	movq	%r12, %r9		# r9 = n (remaining j)

	vzeroall

.Linner_vec:
	cmpq	$8, %r9
	jb	.Linner_scalar

	# x1: A[i*n+j..j+7] * y1[j..j+7]
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4

	# x2: gather A column i, rows j..j+7
	# indices = (j*n + i)*8 + k*8 for k=0..7
	#        = ((j+k)*n + i)*8
	# Let's compute: base_idx = (j*n + i)*8, stride = n*8
	# For each k: idx_k = base_idx + k*(n*8)
	
	movq	%r12, %r10
	movq	%r9, %r11_temp	# can't use r11_temp, let's use different approach

	# j = n - r9
	movq	%r12, %r10
	subq	%r9, %r10		# r10 = j

	# base_offset = (j*n + i) * 8
	movq	%r10, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx		# rdx = j*n + i
	salq	$3, %rdx		# rdx = (j*n + i)*8

	# stride = n*8
	movq	%r12, %rcx
	salq	$3, %rcx		# rcx = n*8

	# Build index vector: [base_offset, base_offset+stride, base_offset+2*stride, ...]
	# Using a constant vector of [0,1,2,3,4,5,6,7] and multiply by stride, add base

	movdqu	.Lc_idx8(%rip), %ymm1	# ymm1 = [0,1,2,3,4,5,6,7] as 64-bit

	vpbroadcastq	%rcx, %ymm0		# ymm0 = [stride, stride, ...]
	vpmulqq	%ymm1, %ymm0, %ymm1	# ymm1 = [0, stride, 2*stride, ...]
	vpbroadcastq	%rdx, %ymm0		# ymm0 = [base_offset, base_offset, ...]
	vaddq	%ymm0, %ymm1, %ymm1	# ymm1 = [base_offset + k*stride]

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
	salq	$3, %rdx
	vmovsd	(%r11,%rdx), %xmm9

	movq	%r10, %rcx
	salq	$3, %rcx		# rcx = j*8
	vmovsd	(%r15,%rcx), %xmm10
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm7, %xmm7

	movq	%r10, %rdx
	imulq	%r12, %rdx
	addq	%rax, %rdx		# rdx = j*n + i
	salq	$3, %rdx
	vmovsd	(%r11,%rdx), %xmm9
	vmovsd	(%rbx,%rcx), %xmm10
	vmulsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8

	incq	%r10
	decq	%r9
	cmpq	$0, %r9
	jne	.Lscalar

.Lreduce:
	# Reduce ymm4 (8 doubles) to scalar
	vextractf128	$1, %ymm4, %xmm9
	vaddpd	%xmm9, %xmm4, %xmm4
	# Now xmm4 has 4 doubles: [a0+a4, a1+a5, a2+a6, a3+a7]
	# Shuffle to add [a0+a4, a0+a4, a2+a6, a2+a6] + [a1+a5, a1+a5, a3+a7, a3+a7]
	vpermilpd	$0x5, %xmm4, %xmm9	# [a0+a4, a0+a4, a2+a6, a2+a6]
	vaddpd	%xmm9, %xmm4, %xmm4	# [a0+a1+a4+a5, a0+a1+a4+a5, a2+a3+a6+a7, a2+a3+a6+a7]
	vpermilpd	$0x1, %xmm4, %xmm9	# [a2+a3+a6+a7, a2+a3+a6+a7, a0+a1+a4+a5, a0+a1+a4+a5]
	vaddpd	%xmm9, %xmm4, %xmm4	# [total, total, total, total]
	vaddsd	%xmm7, %xmm4, %xmm4

	# Update x1[i]
	movq	%rax, %rdx
	salq	$3, %rdx
	vmovsd	(%r13,%rdx), %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, (%r13,%rdx)

	# Reduce ymm6 (8 doubles) to scalar
	vextractf128	$1, %ymm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vpermilpd	$0x5, %xmm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vpermilpd	$0x1, %xmm6, %xmm9
	vaddpd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm8, %xmm6, %xmm6

	# Update x2[i]
	movq	%rax, %rdx
	salq	$3, %rdx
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
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
	.align 32
.Lc_idx8:
	.quad	0, 1, 2, 3, 4, 5, 6, 7

	.section .note.GNU-stack, "", @progbits
