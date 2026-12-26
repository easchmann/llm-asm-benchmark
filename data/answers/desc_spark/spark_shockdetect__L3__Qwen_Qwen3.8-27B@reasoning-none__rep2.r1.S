	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# %rdi = n
	# %rsi = q
	# %xmm0 = tiny
	# %rdx = shock

	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movsd	%xmm0, %xmm6

	cmpq	$0, %rbx
	jle	.Ldone

	movq	$0, %r14

.Lloop:
	# %r14 = i
	imulq	$56, %r14, %r15
	leaq	(%r12,%r15), %rax

	# Cell i-1 at rax
	movsd	(%rax), %xmm0
	movsd	8(%rax), %xmm1
	movsd	32(%rax), %xmm2
	movsd	40(%rax), %xmm3

	# Cell i at rax+56
	movsd	56(%rax), %xmm4
	movsd	64(%rax), %xmm5
	movsd	88(%rax), %xmm7
	movsd	96(%rax), %xmm8

	# Cell i+1 at rax+112
	movsd	112(%rax), %xmm9
	movsd	120(%rax), %xmm10
	movsd	144(%rax), %xmm11
	movsd	152(%rax), %xmm12

	# Condition 1: |pres[i+1]-pres[i-1]| >= min(pres[i-1],pres[i],pres[i+1])
	movsd	%xmm2, %xmm13
	minsd	%xmm7, %xmm13
	minsd	%xmm11, %xmm13

	movsd	%xmm11, %xmm14
	subsd	%xmm2, %xmm14
	movapd	%xmm14, %xmm15
	pxor	%xmm3, %xmm3
	subsd	%xmm14, %xmm15
	maxsd	%xmm15, %xmm14

	ucomisd	%xmm13, %xmm14
	jb	.Lset_zero

	# Condition 2
	# cs[i-1]
	movsd	%xmm0, %xmm13
	comisd	%xmm6, %xmm13
	jae	.Ld1ok
	movapd	%xmm6, %xmm13
.Ld1ok:
	movsd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14
	divsd	%xmm13, %xmm14
	sqrtsd	%xmm14, %xmm14

	# cs[i]
	movsd	%xmm4, %xmm13
	comisd	%xmm6, %xmm13
	jae	.Ld2ok
	movapd	%xmm6, %xmm13
.Ld2ok:
	movsd	%xmm8, %xmm15
	mulsd	%xmm7, %xmm15
	divsd	%xmm13, %xmm15
	sqrtsd	%xmm15, %xmm15
	minsd	%xmm15, %xmm14

	# cs[i+1]
	movsd	%xmm9, %xmm13
	comisd	%xmm6, %xmm13
	jae	.Ld3ok
	movapd	%xmm6, %xmm13
.Ld3ok:
	movsd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15
	divsd	%xmm13, %xmm15
	sqrtsd	%xmm15, %xmm15
	minsd	%xmm15, %xmm14

	movsd	%xmm10, %xmm13
	subsd	%xmm1, %xmm13

	# Multiply min_cs by -0.1
	# Load -0.1 as a double constant
	movapd	.Lconst_neg01, %xmm15
	mulsd	%xmm14, %xmm15

	# Check: (u[i+1] - u[i-1]) <= -0.1 * min_cs
	# i.e., xmm13 <= xmm15
	ucomisd	%xmm15, %xmm13
	jbe	.Lset_one

.Lset_zero:
	movq	$0, (%r13,%r14,8)
	jmp	.Lnext

.Lset_one:
	movq	$1, (%r13,%r14,8)
	jmp	.Lnext

.Lnext:
	incq	%r14
	cmpq	%rbx, %r14
	jl	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align 16
.Lconst_neg01:
	.long	0x3fcbcbcb, 0xbfc9999a  # -0.1

	.section .note.GNU-stack,"",@progbits
