	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx

	movq	%rdi, %r8			# n
	movq	%rsi, %rbx			# x1 (modified pointer)
	movq	%rdx, %rbp			# x2 (modified pointer)
	movq	%rcx, %r14			# y_1 (modifed pointer)
	movq	%r8, %r9			# y_2 (modifed pointer)
	movq	%r9, %r10			# A (modified pointer)

	cmpq	$1, %r8
	jl	.end				# just in case

	.align 16
.rowloop:
	vmovddup (%r9), %ymm13			# v2 = y_2[i]
	xorl	%eax, %eax			# j = 0

	.align 16
.colloop:
	vmovupd	(%r10, %rax, 8), %ymm2		# v0 = A[i*n + j]
	vmovupd	(%r15, %rax, 8), %ymm3		# v1 = A[i*n + j] (not linear)
	vmovupd	(%rbx, %rax, 8), %ymm4		# v2 = x1[j]
	vmovupd	(%rbp, %rax, 8), %ymm5		# v3 = x2[j]

	vfmadd231pd %ymm12, %ymm2, %ymm4
	vfmadd231pd %ymm13, %ymm3, %ymm5

	vfmadd231pd %ymm13, %ymm2, %ymm4
	vfmadd231pd %ymm13, %ymm3, %ymm5
	vaddpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm2, %ymm2
	vfmadd231pd %ymm13, %ymm2, %ymm4
	vfmadd231pd %ymm13, %ymm3, %ymm5

	vmovupd	%ymm4, (%rbx, %rax, 8)		# x1[j] = v2
	vmovupd	%ymm5, (%rbp, %rax, 8)		# x2[j] = v3

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.colloop

.next_row:
	addq	$1, %r8
	cmpq	$1, %r8
	jl	.end
	jmp	.rowloop

.end:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
