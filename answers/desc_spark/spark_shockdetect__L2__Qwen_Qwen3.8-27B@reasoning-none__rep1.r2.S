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
	# rbx = q + 56*i
	movq	%rax, %rcx
	imulq	$56, %rcx
	leaq	(%r13, %rcx), %rbx
	
	# D_i = 0.5*(u[i+1] - u[i-1])
	# u[i-1] = q[7i+1] = offset 8 from rbx
	# u[i+1] = q[7i+9] = offset 72? No:
	# Cell i+1: k = 7*(i+2)+v = 7i+14+v
	# u[i+1]: v=1, k=7i+15, offset = 8*(7i+15 - 7i) = 8*15 = 120
	# u[i-1]: v=1, k=7i+1, offset = 8*(7i+1 - 7i) = 8
	movsd	8(%rbx), %xmm0
	movsd	120(%rbx), %xmm1
	subsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1
	movapd	%xmm1, %xmm2
	
	# G_i = |0.5*(p[i+1]-p[i-1])|
	# p[i-1]: v=4, k=7i+4, offset = 32
	# p[i+1]: v=4, k=7i+18, offset = 8*18 = 144
	movsd	32(%rbx), %xmm3
	movsd	144(%rbx), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	andpd	%xmm12, %xmm4
	movapd	%xmm4, %xmm5
	
	# 0.5*p_min where p_min = min(p[i-1], p[i], p[i+1])
	# p[i-1] = offset 32, p[i] = offset 88, p[i+1] = offset 144
	movsd	32(%rbx), %xmm6
	movsd	88(%rbx), %xmm7
	minsd	%xmm6, %xmm7
	movsd	144(%rbx), %xmm8
	minsd	%xmm7, %xmm8
	mulsd	%xmm14, %xmm8
	
	# c_min = min(c[i-1], c[i], c[i+1])
	# c_j = sqrt(gamma_j * p_j / max(rho_j, tau))
	
	# c[i-1]: rho=offset 0, p=offset 32, gamma=offset 40
	movsd	(%rbx), %xmm9
	movsd	32(%rbx), %xmm10
	movsd	40(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	movapd	%xmm11, %xmm10
	
	# c[i]: rho=offset 56, p=offset 88, gamma=offset 96
	movsd	56(%rbx), %xmm9
	movsd	88(%rbx), %xmm10
	movsd	96(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	minsd	%xmm10, %xmm11
	movapd	%xmm11, %xmm10
	
	# c[i+1]: rho=offset 112, p=offset 144, gamma=offset 152
	movsd	112(%rbx), %xmm9
	movsd	144(%rbx), %xmm10
	movsd	152(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	minsd	%xmm10, %xmm11
	mulsd	%xmm13, %xmm11		# xmm11 = -0.1 * c_min
	
	# Conditions:
	# shock_i = 1 if G_i >= 0.5*p_min AND D_i <= -0.1*c_min
	comisd	%xmm8, %xmm5
	setae	%al
	movb	%al, %sil
	comisd	%xmm11, %xmm2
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
