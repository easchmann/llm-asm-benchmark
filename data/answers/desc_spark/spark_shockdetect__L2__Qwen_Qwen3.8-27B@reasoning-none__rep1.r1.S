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
	# u[i-1] = q[7*(i-1+1)+1] = q[7i+1] = offset 8 from q+56i
	# u[i+1] = q[7*(i+1+1)+1] = q[7i+9] = offset 8+56=64 from q+56i
	movsd	8(%rbx), %xmm0
	movsd	64(%rbx), %xmm1
	subsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1
	movapd	%xmm1, %xmm2
	
	# G_i = |0.5*(p[i+1]-p[i-1])|
	# p[i-1] = q[7*(i-1+1)+4] = q[7i+4] = offset 32 from q+56i
	# p[i+1] = q[7*(i+1+1)+4] = q[7i+12] = offset 32+56=88 from q+56i
	movsd	32(%rbx), %xmm3
	movsd	88(%rbx), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	andpd	%xmm12, %xmm4
	movapd	%xmm4, %xmm5
	
	# 0.5*p_min where p_min = min(p[i-1], p[i], p[i+1])
	# p[i] = q[7*(i+1)+4] = q[7i+11] = offset 32+28=60 from q+56i
	movsd	32(%rbx), %xmm6
	movsd	60(%rbx), %xmm7
	minsd	%xmm6, %xmm7
	movsd	88(%rbx), %xmm8
	minsd	%xmm7, %xmm8
	mulsd	%xmm14, %xmm8
	
	# c_min = min(c[i-1], c[i], c[i+1])
	# c_j = sqrt(gamma_j * p_j / max(rho_j, tau))
	
	# c[i-1]: rho = q[7i+0]=offset 0, p = q[7i+4]=offset 32, gamma = q[7i+5]=offset 40
	movsd	(%rbx), %xmm9
	movsd	32(%rbx), %xmm10
	movsd	40(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	movapd	%xmm11, %xmm10
	
	# c[i]: rho = q[7i+7]=offset 56, p = q[7i+11]=offset 60+... wait
	# Cell i: q[7*(i+1)+v] = q[7i+7+v]
	# rho_i = q[7i+7+0] = offset 56
	# p_i = q[7i+7+4] = offset 60+... 56+32=88? No: 7i+7+4 = 7i+11, offset from q+56i is 7i+11 - 7i = 11*8 = 88? No.
	# q base is r13. q[k] is at r13 + 8*k.
	# q[7i+7+v] is at r13 + 8*(7i+7+v) = r13 + 56i + 56 + 8v.
	# So offset from rbx (which is r13+56i) is 56 + 8v.
	# v=0: offset 56, v=1: offset 64, v=4: offset 88, v=5: offset 96, v=6: offset 104.
	# p_i = v=4, offset 56+32 = 88. Wait, 8*4=32. 56+32=88.
	# But p[i+1] was q[7i+12] = offset 8*12 - 8*7i + 56i... let me recompute.
	# q[7i+12] is at r13 + 8*(7i+12) = r13 + 56i + 96. So offset 96.
	# Let me redo all offsets carefully.
	# rbx = r13 + 56*i
	# q[k] is at r13 + 8*k, so offset from rbx is 8*k - 56*i = 8*(k - 7*i)
	
	# Cell i-1: k = 7*(i-1+1)+v = 7i+v
	#   offset = 8*(7i+v - 7i) = 8*v
	#   v=0 (rho): 0
	#   v=1 (u): 8
	#   v=4 (p): 32
	#   v=5 (gamma): 40
	#   v=6 (e): 48
	#   v=2 (yv): 16
	#   v=3 (zv): 24
	
	# Cell i: k = 7*(i+1)+v = 7i+7+v
	#   offset = 8*(7i+7+v - 7i) = 8*(7+v) = 56+8v
	#   v=0 (rho): 56
	#   v=1 (u): 64
	#   v=4 (p): 88
	#   v=5 (gamma): 96
	#   v=6 (e): 104
	
	# Cell i+1: k = 7*(i+1+1)+v = 7i+14+v
	#   offset = 8*(7i+14+v - 7i) = 8*(14+v) = 112+8v
	#   v=0 (rho): 112
	#   v=1 (u): 120
	#   v=4 (p): 144
	#   v=5 (gamma): 152
	#   v=6 (e): 160
	
	# So let me redo:
	# D_i = 0.5*(u[i+1] - u[i-1])
	#   u[i+1] = offset 120, u[i-1] = offset 8
	# G_i = |0.5*(p[i+1]-p[i-1])|
	#   p[i+1] = offset 144, p[i-1] = offset 32
	# p_min = min(p[i-1], p[i], p[i+1])
	#   p[i-1]=32, p[i]=88, p[i+1]=144
	# c[i-1]: rho=0, p=32, gamma=40
	# c[i]: rho=56, p=88, gamma=96
	# c[i+1]: rho=112, p=144, gamma=152
	
.L_loop_body2:
	# rbx = q + 56*i (already computed)
	
	# D_i = 0.5*(u[i+1] - u[i-1])
	movsd	8(%rbx), %xmm0
	movsd	120(%rbx), %xmm1
	subsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm1
	movapd	%xmm1, %xmm2
	
	# G_i = |0.5*(p[i+1]-p[i-1])|
	movsd	32(%rbx), %xmm3
	movsd	144(%rbx), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	andpd	%xmm12, %xmm4
	movapd	%xmm4, %xmm5
	
	# 0.5*p_min
	movsd	32(%rbx), %xmm6
	movsd	88(%rbx), %xmm7
	minsd	%xmm6, %xmm7
	movsd	144(%rbx), %xmm8
	minsd	%xmm7, %xmm8
	mulsd	%xmm14, %xmm8
	
	# c_min
	# c[i-1]
	movsd	(%rbx), %xmm9
	movsd	32(%rbx), %xmm10
	movsd	40(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	movapd	%xmm11, %xmm10
	
	# c[i]
	movsd	56(%rbx), %xmm9
	movsd	88(%rbx), %xmm10
	movsd	96(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	minsd	%xmm10, %xmm11
	movapd	%xmm11, %xmm10
	
	# c[i+1]
	movsd	112(%rbx), %xmm9
	movsd	144(%rbx), %xmm10
	movsd	152(%rbx), %xmm11
	maxsd	%xmm15, %xmm9
	mulsd	%xmm10, %xmm11
	divsd	%xmm9, %xmm11
	sqrtsd	%xmm11, %xmm11
	minsd	%xmm10, %xmm11
	mulsd	%xmm13, %xmm11
	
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
	jl	.L_loop_body2
	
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
