	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# Preserve the callee-saved registers used below.
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save the arguments in their long-lived registers.
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = current x1 element
	movq	%rdx, %r14		# r14 = x2 base
	movq	%rcx, %r15		# r15 = y_1 base
	movq	%r8,  %rbx		# rbx = current y_2 element
	movq	%r9,  %rbp		# rbp = current row of A

	movq	%r12, %r10
	andq	$-4, %r10		# r10 = n rounded down to a multiple of 4

	movq	%r12, %r11
	shlq	$3, %r11		# r11 = row stride in bytes (8*n)

	xorl	%eax, %eax		# i = 0

.Louter_loop:
	cmpq	%r12, %rax
	jge	.Ldone

	vxorpd	%ymm0, %ymm0, %ymm0	# Four-lane dot-product accumulator
	vbroadcastsd (%rbx), %ymm1	# ymm1 = y_2[i] in every lane
	xorl	%ecx, %ecx		# j = 0

.Lvector_loop:
	cmpq	%r10, %rcx
	jge	.Lreduce

	# Load A[i,j..j+3] once and use it for both results.
	vmovupd	(%rbp,%rcx,8), %ymm2

	# Accumulate A[i,j..j+3] * y_1[j..j+3].
	vmulpd	(%r15,%rcx,8), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	# x2[j..j+3] += A[i,j..j+3] * y_2[i].
	vmulpd	%ymm1, %ymm2, %ymm3
	vmovupd	(%r14,%rcx,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rcx,8)

	addq	$4, %rcx
	jmp	.Lvector_loop

.Lreduce:
	# Sum the four accumulator lanes into the low lane of xmm0.
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lscalar_tail:
	cmpq	%r12, %rcx
	jge	.Lstore_x1

	vmovsd	(%rbp,%rcx,8), %xmm2		# A[i,j]

	# Add this element to the row dot product.
	vmulsd	(%r15,%rcx,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# Contribute the same A element to x2[j].
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	(%r14,%rcx,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rcx,8)

	incq	%rcx
	jmp	.Lscalar_tail

.Lstore_x1:
	vaddsd	(%r13), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)

	addq	%r11, %rbp		# Advance to the next row of A
	addq	$8, %r13		# Advance x1 pointer
	addq	$8, %rbx		# Advance y_2 pointer
	incq	%rax
	jmp	.Louter_loop

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
