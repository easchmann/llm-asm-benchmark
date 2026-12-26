	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Args: %rdi=n, %rsi=m, %rdx=alpha(bits), %rcx=beta(bits), %r8=C, %r9=A
	movq	%rdi, %rbx	# rbx = n
	movq	%rsi, %r12	# r12 = m
	movq	%r8, %r13	# r13 = C
	movq	%r9, %r14	# r14 = A
	movq	%rdx, 16(%rsp)	# alpha
	movq	%rcx, 24(%rsp)	# beta

	# m/4 and m%4
	movq	%r12, %rax
	shr	%rax, 2
	movq	%r15, %rax	# r15 = m/4
	movq	%r12, %rcx
	andl	$3, %ecx		# ecx = m%4

	# alpha -> xmm0, beta -> xmm1
	movsd	16(%rsp), %xmm0
	movsd	24(%rsp), %xmm1

	# i = 0
	movl	$0, %esi

.Louter:
	cmpl	%ebx, %esi
	je	.Ldone
	movl	$0, %edi		# j = 0

.Lmid:
	cmpl	%esi, %edi
	ja	.Lnext_i

	# Zero accumulators (4 x ymm for 4-lane unroll... but let's use 1 ymm for simplicity)
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator

	# ptrA_i = A + i*m*8, ptrA_j = A + j*m*8
	movq	%r12, %rax
	imulq	%rsi, %rax
	leaq	(,%rax,8), %rax
	leaq	(%r14, %rax), %rax
	movq	%r12, %rcx
	imulq	%rdi, %rcx
	leaq	(,%rcx,8), %rcx
	leaq	(%r14, %rcx), %rcx
	movq	%rax, %r8	# r8 = ptr A[i]
	movq	%rcx, %r9	# r9 = ptr A[j]

	# Vector loop
	movq	%r15, %rax	# rax = m/4
	je	.Lrem

.Lvec:
	vmovupd	(%r8), %ymm3
	vmovupd	(%r9), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jne	.Lvec

	# Remainder
	movl	%ecx, %eax	# eax = m%4
	je	.Ldot_done

.Lrem:
	vmovsd	(%r8), %xmm5
	vmovsd	(%r9), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	addq	$8, %r8
	addq	$8, %r9
	decl	%eax
	jne	.Lrem

.Ldot_done:
	# Horizontal sum ymm2
	vextractf128	$1, %ymm2, %xmm3	# high 128
	vaddpd	%xmm2, %xmm3, %xmm3	# low + high (2 doubles)
	vextractf128	$1, %xmm3, %xmm4	# upper double
	vaddsd	%xmm3, %xmm4, %xmm4	# scalar dot product

	# C[i][j] = alpha*dot + beta*C[i][j]
	movq	%rbx, %rax
	imulq	%rsi, %rax
	addq	%rdi, %rax
	leaq	(,%rax,8), %rax
	leaq	(%r13, %rax), %rax
	movsd	(%rax), %xmm5
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * dot
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * C
	vaddsd	%xmm5, %xmm4, %xmm4
	movsd	%xmm4, (%rax)

.Lnext_i:
	incl	%edi
	jmp	.Lmid

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack, "", @progbits
