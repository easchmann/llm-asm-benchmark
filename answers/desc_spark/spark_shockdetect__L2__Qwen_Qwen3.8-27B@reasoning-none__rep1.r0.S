	.text
	.globl spark_shockdetect
	.p2align 4
spark_shockdetect:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Parameters:
	# RDI = n
	# RSI = q
	# XMM0 = tiny
	# RDX = shock
	
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r12		# r12 = shock
	movapd	%xmm0, %xmm15	# xmm15 = tiny (tau)
	
	# Load constants
	movsd	.LC_half(%rip), %xmm14		# xmm14 = 0.5
	movsd	.LC_neg_tenth(%rip), %xmm13	# xmm13 = -0.1
	movsd	.LC_sign_mask(%rip), %xmm12	# xmm12 = 0x7FFFFFFFFFFFFFFF
	
	movq	$0, %rax		# i = 0
	jmp	.L_loop_test

.L_loop_body:
	leaq	(%r13, %rax, 56), %rbx	# rbx = q + 56*i
	
	# D_i = 0.5*(u[i+1] - u[i-1])
	movsd	8(%rbx), %xmm0
	movsd	120(%rbx), %xmm1
	subsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1
	movapd	%xmm1, %xmm2
	
	# G_i = |0.5*(p[i+1]-p[i-1])|
	movsd	32(%rbx), %xmm3
	movsd	160(%rbx), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	andpd	%xmm12, %xmm4
	movapd	%xmm4, %xmm5
	
	# 0.5*p_min
	movsd	96(%rbx), %xmm6
	movsd	160(%rbx), %xmm7
	minsd	%xmm6, %xmm3
	minsd	%xmm7, %xmm3
	mulsd	%xmm14, %xmm3
	
	# c_min
	movsd	(%rbx), %xmm8
	movsd	40(%rbx), %xmm9
	movsd	32(%rbx), %xmm10
	maxsd	%xmm15, %xmm8
	mulsd	%xmm9, %xmm10
	divsd	%xmm8, %xmm10
	sqrtsd	%xmm10, %xmm10
	
	movsd	56(%rbx), %xmm8
	movsd	104(%rbx), %xmm9
	movsd	96(%rbx), %xmm6
	maxsd	%xmm15, %xmm8
	mulsd	%xmm9, %xmm6
	divsd	%xmm8, %xmm6
	sqrtsd	%xmm6, %xmm6
	minsd	%xmm6, %xmm10
	
	movsd	112(%rbx), %xmm8
	movsd	168(%rbx), %xmm9
	movsd	160(%rbx), %xmm6
	maxsd	%xmm15, %xmm8
	mulsd	%xmm9, %xmm6
	divsd	%xmm8, %xmm6
	sqrtsd	%xmm6, %xmm6
	minsd	%xmm6, %xmm10
	mulsd	%xmm13, %xmm10
	
	# Conditions
	comisd	%xmm3, %xmm5
	setae	%al
	movb	%al, %sil
	comisd	%xmm10, %xmm2
	setbe	%al
	andb	%al, %sil
	movzbl	%sil, %r15
	movq	%r15, (%r12, %rax, 8)
	
	addq	$1, %rax

.L_loop_test:
	cmpq	%r14, %rax
	jl	.L_loop_body
	
	leaveq
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.p2align 3
.LC_half:
	.long	0x00000000
	.long	0x3FE00000
.LC_neg_tenth:
	.long	0x9999999A
	.long	0xBFB99999
.LC_sign_mask:
	.long	0xFFFFFFFF
	.long	0x7FFFFFFF
