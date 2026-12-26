	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# System V AMD64 ABI:
#   rdi = n
#   rsi = q
#   rdx = tiny (double)
#   rcx = shock

spark_shockdetect:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q base
	movsd	%edx, %xmm0		# tiny (lower 64 bits of rdx)
	movapd	%xmm0, %xmm15	# xmm15 = tiny (saved)
	movq	%rcx, %r14		# r14 = shock

	movq	$0, %rax		# rax = i, starting at 0

.Lloop_test:
	cmpq	%r12, %rax
	jge	.Ldone

.Lloop_body:
	# r12 = n, r13 = q base, r14 = shock, xmm15 = tiny, rax = i
	# Compute base offset for cell (i-1)
	# Cell k is at q[7*(k+1)+v], so cell (i-1) is at q[7*i + v]
	# Offset in bytes = 7*i*8 = 56*i
	movq	%rax, %rbx
	salq	$3, %rbx		# rbx = i * 8
	movq	%rbx, %r15		# temp
	movq	$7, %r11
	imulq	%r11, %r15		# r15 = i * 8 * 7 = i * 56
	movq	%rbx, %r15		# reset rbx = i * 8
	# Actually let's just compute offset = 56*i directly
	movq	%rax, %rbx
	salq	$3, %rbx		# rbx = i*8
	movq	$56, %r11
	imulq	%r11, %rbx		# rbx = i*56
	leaq	(%r13,%rbx), %rbx	# rbx = &q[7*i] = start of cell (i-1)

	# Load pressures for min computation
	# p_{i-1} at offset 32 (5th double, index 4*8=32)
	# p_i at offset 88 (56+32)
	# p_{i+1} at offset 144 (112+32)
	movsd	32(%rbx), %xmm0		# p_{i-1}
	movsd	88(%rbx), %xmm1		# p_i
	movsd	144(%rbx), %xmm2		# p_{i+1}

	# Find min pressure
	movapd	%xmm0, %xmm3		# min = p_{i-1}
	comisd	%xmm1, %xmm3
	cmovge	%xmm1, %xmm3		# min(min, p_i)
	comisd	%xmm2, %xmm3
	cmovge	%xmm2, %xmm3		# min(min, p_{i+1})
	# xmm3 = min_pressure

	# Condition 1: |p_{i+1} - p_{i-1}| >= min_pressure
	movapd	%xmm2, %xmm4		# p_{i+1}
	subsd	%xmm0, %xmm4		# p_{i+1} - p_{i-1}
	# Take absolute value
	movq	$-9223372036854775808, %r8
	movq	%r8, %xmm5
	xorpd	%xmm5, %xmm4		# abs(p_{i+1} - p_{i-1})
	comisd	%xmm3, %xmm4
	setae	%al		# al = 1 if condition 1 is true

	# Load x-velocities
	# u_{i-1} at offset 8 (2nd double, index 1*8=8)
	# u_{i+1} at offset 120 (112+8)
	movsd	8(%rbx), %xmm6		# u_{i-1}
	movsd	120(%rbx), %xmm7		# u_{i+1}
	subsd	%xmm6, %xmm7		# u_diff = u_{i+1} - u_{i-1}

	# Compute sound speeds for all three cells
	# Sound speed c = sqrt(gamma * pressure / rho)
	# Use max(rho, tiny) as effective density

	# Cell (i-1): rho at 0, p at 32, gamma at 40
	movsd	0(%rbx), %xmm0		# rho_{i-1}
	comisd	%xmm15, %xmm0
	cmovb	%xmm15, %xmm0		# effective_rho = max(rho, tiny)
	movsd	32(%rbx), %xmm1		# p_{i-1}
	movsd	40(%rbx), %xmm2		# gamma_{i-1}
	mulsd	%xmm1, %xmm2		# gamma * p
	divsd	%xmm0, %xmm2		# / rho
	sqrtsd	%xmm2, %xmm2		# c_{i-1}

	# Cell i: rho at 56, p at 88, gamma at 96
	movsd	56(%rbx), %xmm0		# rho_i
	comisd	%xmm15, %xmm0
	cmovb	%xmm15, %xmm0
	movsd	88(%rbx), %xmm1		# p_i
	movsd	96(%rbx), %xmm3		# gamma_i
	mulsd	%xmm1, %xmm3		# gamma * p
	divsd	%xmm0, %xmm3		# / rho
	sqrtsd	%xmm3, %xmm3		# c_i

	# Cell (i+1): rho at 112, p at 144, gamma at 152
	movsd	112(%rbx), %xmm0		# rho_{i+1}
	comisd	%xmm15, %xmm0
	cmovb	%xmm15, %xmm0
	movsd	144(%rbx), %xmm1		# p_{i+1}
	movsd	152(%rbx), %xmm4		# gamma_{i+1}
	mulsd	%xmm1, %xmm4		# gamma * p
	divsd	%xmm0, %xmm4		# / rho
	sqrtsd	%xmm4, %xmm4		# c_{i+1}

	# Find min sound speed among c_{i-1} (xmm2), c_i (xmm3), c_{i+1} (xmm4)
	movapd	%xmm2, %xmm5		# min = c_{i-1}
	comisd	%xmm3, %xmm5
	cmovge	%xmm3, %xmm5		# min(min, c_i)
	comisd	%xmm4, %xmm5
	cmovge	%xmm4, %xmm5		# min(min, c_{i+1})
	# xmm5 = min_sound_speed

	# Condition 2: u_diff <= -0.2 * min_sound_speed
	# -0.2 in double: 0xBFC999999999999A
	movq	$-4607182418800017408, %r8
	movq	%r8, %xmm6
	mulsd	%xmm5, %xmm6		# -0.2 * min_sound_speed
	# u_diff is in xmm7
	comisd	%xmm6, %xmm7		# u_diff vs -0.2 * min_cs
	setbe	%ah		# ah = 1 if u_diff <= threshold

	# Combine conditions
	andb	%ah, %al
	cmpb	$0, %al
	jz	.Lno_shock
	movq	$1, %r8
	jmp	.Lstore_shock
.Lno_shock:
	movq	$0, %r8
.Lstore_shock:
	movq	%r8, (%r14,%rax,8)	# shock[i] = r8

	incl	%rax
	jmp	.Lloop_test

.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
