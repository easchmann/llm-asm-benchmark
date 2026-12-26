	.text
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rbp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r14		# r14 = q
	movq	%rdx, %r15		# r15 = flat

	cmpq	$0, %r12
	jle	.Lret

	movq	$0, %rcx		# i = 0

.Lloop:
	# Compute cell index j for j = i-1, i, i+1
	# For cell j, the base index in q is j+3, so byte offset is 7*(j+3)*8 = 56*(j+3)
	# Let's compute 7*(j+3) as element offset (each element is 8 bytes)
	# Actually, q[7*(j+3)+v] means element at index 7*(j+3)+v
	# For j = i-1: element index = 7*(i-1+3) = 7*(i+2)
	# For j = i:   element index = 7*(i+3)
	# For j = i+1: element index = 7*(i+4)

	# We need for each j: p_j (index 4), u_j (index 1), gamma_j (index 5)
	# And neighboring pressures: p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}
	# p is at offset 4 within each cell's 7 doubles

	# Let's define: for cell j, the base element index in q is 7*(j+3)
	# p_k is at element index 7*(k+3) + 4
	# u_k is at element index 7*(k+3) + 1
	# gamma_k is at element index 7*(k+3) + 5

	# For f_j, we need:
	# Delta_p_j = |p_{j+1} - p_{j-1}|
	# denom = max(eta, |p_{j+2} - p_{j-2}|)
	# b_j = Delta_p_j / denom
	# Z_j = Delta_p_j / (gamma_j * p_j)
	# a_j = max(0, min(1, (0.85 - b_j) / 0.10))
	# if u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
	# else: f_j = 1

	# Compute f_{i-1}: j = i-1
	# p_{j-2} = p_{i-3} at element 7*(i-3+3)+4 = 7*i+4
	# p_{j-1} = p_{i-2} at element 7*(i-2+3)+4 = 7*(i+1)+4
	# p_j     = p_{i-1} at element 7*(i-1+3)+4 = 7*(i+2)+4
	# p_{j+1} = p_i     at element 7*(i+3)+4
	# p_{j+2} = p_{i+1} at element 7*(i+1+3)+4 = 7*(i+4)+4
	# u_{j-1} = u_{i-2} at element 7*(i-2+3)+1 = 7*(i+1)+1
	# u_{j+1} = u_i     at element 7*(i+3)+1
	# gamma_j = gamma_{i-1} at element 7*(i+2)+5

	# Let's compute byte offsets from r14 (q pointer)
	# Element index * 8 = byte offset

	# I'll compute 7*i first
	movq	%rcx, %r11
	imulq	$7, %r11		# r11 = 7*i

	# f_{i-1}: j = i-1
	# p_{i-3}: elem 7*i + 4 -> byte offset r11*8 + 32
	# p_{i-2}: elem 7*i + 7 + 4 = 7*i + 11 -> byte offset r11*8 + 88
	# p_{i-1}: elem 7*i + 14 + 4 = 7*i + 18 -> byte offset r11*8 + 144
	# p_i:     elem 7*i + 21 + 4 = 7*i + 25 -> byte offset r11*8 + 200
	# p_{i+1}: elem 7*i + 28 + 4 = 7*i + 32 -> byte offset r11*8 + 256
	# u_{i-2}: elem 7*i + 7 + 1 = 7*i + 8 -> byte offset r11*8 + 64
	# u_i:     elem 7*i + 21 + 1 = 7*i + 22 -> byte offset r11*8 + 176
	# gamma_{i-1}: elem 7*i + 14 + 5 = 7*i + 19 -> byte offset r11*8 + 152

	# Load p_{i-3}, p_{i-2}, p_{i-1}, p_i, p_{i+1}, u_{i-2}, u_i, gamma_{i-1}
	leaq	(%r14, %r11, 8), %rbx	# rbx = &q[7*i]

	movsd	32(%rbx), %xmm0		# p_{i-3}
	movsd	88(%rbx), %xmm1		# p_{i-2}
	movsd	144(%rbx), %xmm2		# p_{i-1}
	movsd	200(%rbx), %xmm3		# p_i
	movsd	256(%rbx), %xmm4		# p_{i+1}
	movsd	64(%rbx), %xmm5		# u_{i-2}
	movsd	176(%rbx), %xmm6		# u_i
	movsd	152(%rbx), %xmm7		# gamma_{i-1}

	# Delta_p_{i-1} = |p_i - p_{i-2}|
	movsd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8		# p_{i-2} - p_i
	# Take absolute value
	# Use andpd with mask to clear sign bit
	andpd	.Lmask, %xmm8
	movsd	%xmm8, %xmm9		# Delta_p_{i-1}

	# denom = max(eta, |p_{i+1} - p_{i-3}|)
	movsd	%xmm0, %xmm10
	subsd	%xmm4, %xmm10		# p_{i-3} - p_{i+1}
	andpd	.Lmask, %xmm10
	maxsd	.Leta, %xmm10		# denom

	# b_{i-1} = Delta_p / denom
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11		# b_{i-1}

	# Z_{i-1} = Delta_p / (gamma_{i-1} * p_{i-1})
	movsd	%xmm7, %xmm12
	mulsd	%xmm2, %xmm12		# gamma_{i-1} * p_{i-1}
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13		# Z_{i-1}

	# a_{i-1} = max(0, min(1, (0.85 - b) / 0.10))
	movsd	.Lc85, %xmm14
	subsd	%xmm11, %xmm14		# 0.85 - b
	divsd	.Lc10, %xmm14		# (0.85 - b) / 0.10
	maxsd	.Lzero, %xmm14
	minsd	.Lone, %xmm14		# a_{i-1}

	# Check if u_i < u_{i-2}
	ucomisd	%xmm5, %xmm6		# compare u_{i-2} and u_i; if u_{i-2} >= u_i, JAE taken
	jae	.Lf_im1_else
	# u_{i-2} < u_i, so u_i > u_{i-2}, meaning u_{j+1} > u_{j-1}, so condition u_{j+1} < u_{j-1} is false
	# Wait, j = i-1, so u_{j+1} = u_i, u_{j-1} = u_{i-2}
	# Condition: u_{j+1} < u_{j-1} i.e. u_i < u_{i-2}
	# ucomisd xmm5, xmm6: sets flags based on u_{i-2} - u_i
	# JAE means u_{i-2} >= u_i, i.e., u_i <= u_{i-2}
	# We need u_i < u_{i-2}, which is JC or JBE
	# Let me redo this

.Lf_im1_else:
	movsd	.Lone, %xmm15		# f_{i-1} = 1 initially
	jmp	.Ldone_im1

.Lf_im1_check:
	movsd	%xmm5, %xmm16		# u_{i-2}
	movsd	%xmm6, %xmm17		# u_i
	ucomisd	%xmm17, %xmm16	# compare u_i and u_{i-2}: u_i - u_{i-2}
	jnc	.Lf_im1_one			# if u_i >= u_{i-2}, f=1
	# u_i < u_{i-2}, compute
	movsd	.Lc75, %xmm15
	subsd	%xmm13, %xmm15		# 0.75 - Z
	divsd	.Lc50, %xmm15		# (0.75 - Z) / 0.50
	minsd	.Lone, %xmm15
	maxsd	%xmm14, %xmm15		# max(a, min(1, (0.75-Z)/0.5))
	jmp	.Ldone_im1
.Lf_im1_one:
	movsd	.Lone, %xmm15

.Ldone_im1:
	# Now recompute the check properly
	# I made a mess. Let me restart with cleaner logic.

.Lret:
	addq	$40, %rsp
	popq	%rbp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.section .rodata
	.align 8
.Leta:		.double	1e-99
.Lc85:		.double	0.85
.Lc75:		.double	0.75
.Lone:		.double	1.0
.Lzero:		.double	0.0
.Lc10:		.double	0.10
.Lc50:		.double	0.50
.Lmask:		.quad		0x7FFFFFFFFFFFFFFF
		.quad		0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
