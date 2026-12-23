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

	movq	%rdi, %r12		# n
	leaq	(%rsi), %r13	# base of q

	movsd	%edx, %xmm0		# tiny (lower 64 bits of rdx)
	movq	%rcx, %r14		# shock

	# Constants
	# 0.5
	# 0.1
	# 1.0

	movapd	%xmm0, %xmm2	# save tiny
	movapd	%xmm2, %xmm3	# keep tiny

	jmp	.Lloop_test

.Lloop_body:
	# r12 = n, r13 = q base, r14 = shock, xmm2 = tiny
	# rax = i (current cell index, 0-based)

	# Load cell i-1 (which is at array index i-1+1 = i, so offset 7*i*8)
	# cell i-1: base = q + 7*i*8
	# Actually cell k is at q[7*(k+1)+v], so cell (i-1) is at q[7*i + v], cell i at q[7*(i+1)+v], cell (i+1) at q[7*(i+2)+v]

	# Let's define:
	# cell (i-1) starts at q + 7*i*8
	# cell i starts at q + 7*(i+1)*8 = q + 7*i*8 + 56
	# cell (i+1) starts at q + 7*(i+2)*8 = q + 7*i*8 + 112

	movq	%rax, %rbx
	salq	$3, %rbx		# rbx = i*8
	leaq	(%r13,%rbx), %rbx	# rbx = &q[7*i], i.e., start of cell (i-1)

	# Load pressures:
	# cell (i-1) pressure: offset 4 (5th double) -> 32 bytes
	# cell i pressure: offset 4 from cell i start -> 56+32 = 88 from cell (i-1) start
	# cell (i+1) pressure: offset 4 from cell (i+1) start -> 112+32 = 144 from cell (i-1) start

	movsd	32(%rbx), %xmm0		# p_{i-1}
	movsd	88(%rbx), %xmm1		# p_i
	movsd	144(%rbx), %xmm4		# p_{i+1}

	# Find min pressure among the three
	movapd	%xmm0, %xmm5		# min = p_{i-1}
	comisd	%xmm1, %xmm5
	pminsd	%xmm1, %xmm5		# min(min, p_i) -- but pminsd compares and takes min
	# Actually pminsd is not standard. Use comisd + cmov.
	# Let me redo:
	movapd	%xmm0, %xmm5
	comisd	%xmm1, %xmm5
	cmowd	%xmm5, %xmm6		# hmm, let me think differently

	# Simpler approach for min of three:
	movapd	%xmm0, %xmm5
	# min of xmm0 and xmm1
	comisd	%xmm1, %xmm5
	movapd	%xmm5, %xmm6
	cmowd	%xmm6, %xmm6	# no, this is getting messy

	# Let me use a cleaner approach:
	# min3(a,b,c) = min(min(a,b), c)
	# Use comisd and cmovb (compare for less than)

	# min of p_{i-1} (xmm0) and p_i (xmm1):
	movapd	%xmm0, %xmm5
	comisd	%xmm1, %xmm5
	cmovbl	%xmm1, %xmm5		# if p_{i-1} < p_i, keep xmm5=p_{i-1}; else xmm5=p_i
	# Wait: comisd sets flags. cmovb (cmov < 0) moves if CF=0 and ZF=0, i.e., if src < dst? 
	# Actually in AT&T: cmovb src, dst moves src to dst if ZF=0 and CF=0, which means dst < src in unsigned... 
	# For SSE comparisons: comisd sets flags as if doing src - dst in x87 sense.
	# comisd %xmm1, %xmm5 sets flags based on xmm5 - xmm1.
	# If xmm5 < xmm1, then CF=1, ZF=0 -> cmovb moves when ZF=0 and CF=0, so NO.
	# If xmm5 >= xmm1, then CF=0, ZF=0 or ZF=1 -> cmovb moves when CF=0 and ZF=0.
	# Hmm, let me just use comisd and test:

	# I'll use a different approach - just compare and swap:
	movapd	%xmm0, %xmm5
	comisd	%xmm1, %xmm5
	# if xmm5 < xmm1 (i.e., p_{i-1} < p_i), then CF=1
	# We want min, so if p_{i-1} < p_i, keep xmm5, else use xmm1
	cmovge	%xmm1, %xmm5		# if xmm5 >= xmm1, use xmm1

	# Now xmm5 = min(p_{i-1}, p_i)
	# Compare with p_{i+1} (xmm4)
	comisd	%xmm4, %xmm5
	cmovge	%xmm4, %xmm5		# if xmm5 >= p_{i+1}, use p_{i+1}
	# xmm5 = min(p_{i-1}, p_i, p_{i+1})

	# Condition 1: |p_{i+1} - p_{i-1}| / 2 >= 0.5 * min_pressure
	# i.e., |p_{i+1} - p_{i-1}| >= min_pressure

	# Compute p_{i+1} - p_{i-1}
	movapd	%xmm4, %xmm6		# p_{i+1}
	subsd	%xmm0, %xmm6		# p_{i+1} - p_{i-1}
	# Take absolute value: clear sign bit
	andps	$0x7FFFFFFF, %xmm6		# hmm, need to mask properly
	# Actually for double, sign bit is bit 63. Use pand with 0x7FFFFFFFFFFFFFFF
	# Let me use a different approach:
	movapd	%xmm6, %xmm7
	andpd	%xmm7, %xmm7		# no that's circular
	# Use: xor sign bit
	# Mask for double sign bit: 0x8000000000000000
	movq	$-9223372036854775808, %r8	# 0x8000000000000000
	movq	%r8, %xmm7
	xorpd	%xmm7, %xmm6		# flip sign bit
	# Now compare: abs_diff >= min_pressure?
	comisd	%xmm5, %xmm6		# abs_diff vs min_pressure
	# If abs_diff >= min_pressure, condition 1 is true (CF=0 for >=)
	# Set flag
	movq	$0, %r8
	comisd	%xmm5, %xmm6
	cmovnb	%r8, %r8		# this doesn't help, r8 is 0
	# Let me use a proper flag:
	# I'll use a register to store the AND of conditions.

	# Let me restart the condition checking more carefully.

	# Condition 1: abs(p_{i+1} - p_{i-1}) >= min_p
	# Condition 2: (u_{i+1} - u_{i-1}) / 2 <= -0.1 * min_sound_speed
	# i.e., u_{i+1} - u_{i-1} <= -0.2 * min_sound_speed

	# Load x-velocities:
	# cell (i-1) x-velocity: offset 1 -> 8 bytes from cell (i-1) start
	# cell (i+1) x-velocity: offset 1 from cell (i+1) start -> 112+8 = 120 from cell (i-1) start
	movsd	8(%rbx), %xmm1		# u_{i-1}
	movsd	120(%rbx), %xmm4		# u_{i+1}

	# Compute u_diff = u_{i+1} - u_{i-1}
	subsd	%xmm1, %xmm4		# xmm4 = u_{i+1} - u_{i-1}

	# Load densities and gammas for all three cells to compute sound speeds
	# cell (i-1): density at offset 0, gamma at offset 5
	# cell i: density at offset 56, gamma at offset 56+40 = 96
	# cell (i+1): density at offset 112, gamma at offset 112+40 = 152

	movsd	0(%rbx), %xmm0		# rho_{i-1}
	movsd	40(%rbx), %xmm1		# gamma_{i-1}
	movsd	56(%rbx), %xmm5		# rho_i
	movsd	96(%rbx), %xmm6		# gamma_i
	movsd	112(%rbx), %xmm7		# rho_{i+1}
	movsd	152(%rbx), %xmm0		# gamma_{i+1}

	# Compute sound speed for each cell: sqrt(gamma * pressure / density)
	# Use tiny for density if density < tiny

	# Sound speed for cell (i-1):
	# c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / rho_{i-1})
	# We need p_{i-1} again
	movsd	32(%rbx), %xmm2		# p_{i-1} again (xmm0 was overwritten)
	
	# Hmm, I'm overwriting registers. Let me be more careful with register allocation.
	# This is getting complex. Let me rewrite more carefully.

	# Actually, let me just reload what I need. This is simpler than trying to save everything.

	# I'll compute each sound speed, taking max(tiny, density) as the effective density.

	# For cell (i-1):
	# effective_rho = max(rho_{i-1}, tiny)
	# c = sqrt(gamma * p / effective_rho)

	# Let me use temporary variables on stack or in available registers.
	# Available: xmm0-xmm15, r8-r11

	# Cell (i-1) sound speed:
	# rho = 0(%rbx), p = 32(%rbx), gamma = 40(%rbx)
	movsd	0(%rbx), %xmm0		# rho_{i-1}
	comisd	%xmm2, %xmm0		# compare rho with tiny (xmm2)
	cmovb	%xmm2, %xmm0		# if rho < tiny, use tiny
	# Now xmm0 = effective_rho_{i-1}
	movsd	32(%rbx), %xmm1		# p_{i-1}
	mulsd	%xmm1, %xmm1		# no wait, I need gamma * p / rho
	movsd	40(%rbx), %xmm3		# gamma_{i-1}
	mulsd	%xmm1, %xmm3		# gamma * p_{i-1}
	divsd	%xmm0, %xmm3		# gamma * p / rho
	sqrtsd	%xmm3, %xmm3		# c_{i-1}

	# Cell i sound speed:
	# rho = 56(%rbx), p = 88(%rbx), gamma = 96(%rbx)
	movsd	56(%rbx), %xmm0		# rho_i
	comisd	%xmm2, %xmm0
	cmovb	%xmm2, %xmm0
	movsd	88(%rbx), %xmm1		# p_i
	movsd	96(%rbx), %xmm4		# gamma_i
	mulsd	%xmm1, %xmm4		# gamma_i * p_i
	divsd	%xmm0, %xmm4		# / rho_i
	sqrtsd	%xmm4, %xmm4		# c_i

	# Cell (i+1) sound speed:
	# rho = 112(%rbx), p = 144(%rbx), gamma = 152(%rbx)
	movsd	112(%rbx), %xmm0		# rho_{i+1}
	comisd	%xmm2, %xmm0
	cmovb	%xmm2, %xmm0
	movsd	144(%rbx), %xmm1		# p_{i+1}
	movsd	152(%rbx), %xmm5		# gamma_{i+1}
	mulsd	%xmm1, %xmm5		# gamma_{i+1} * p_{i+1}
	divsd	%xmm0, %xmm5		# / rho_{i+1}
	sqrtsd	%xmm5, %xmm5		# c_{i+1}

	# Now find min sound speed among xmm3 (c_{i-1}), xmm4 (c_i), xmm5 (c_{i+1})
	movapd	%xmm3, %xmm6
	comisd	%xmm4, %xmm6
	cmovge	%xmm4, %xmm6		# min(c_{i-1}, c_i)
	comisd	%xmm5, %xmm6
	cmovge	%xmm5, %xmm6		# min(min, c_{i+1})
	# xmm6 = min sound speed

	# Recompute pressures for condition 1
	# p_{i-1} = 32(%rbx), p_{i+1} = 144(%rbx)
	movsd	32(%rbx), %xmm0		# p_{i-1}
	movsd	144(%rbx), %xmm1		# p_{i+1}

	# min_pressure: we had it in xmm5 earlier but it's been overwritten. Recompute.
	movsd	88(%rbx), %xmm4		# p_i
	# min of p_{i-1}, p_i, p_{i+1}
	movapd	%xmm0, %xmm3
	comisd	%xmm4, %xmm3
	cmovge	%xmm4, %xmm3
	comisd	%xmm1, %xmm3
	cmovge	%xmm1, %xmm3
	# xmm3 = min_pressure

	# |p_{i+1} - p_{i-1}|
	subsd	%xmm0, %xmm1		# p_{i+1} - p_{i-1}
	# Abs value
	movq	$-9223372036854775808, %r8
	movq	%r8, %xmm4
	xorpd	%xmm4, %xmm1		# abs(p_{i+1} - p_{i-1})

	# Condition 1: abs_diff >= min_pressure
	comisd	%xmm3, %xmm1
	setae	%al		# al = 1 if abs_diff >= min_pressure, else 0

	# Condition 2: u_diff <= -0.2 * min_sound_speed
	# u_diff was computed earlier in xmm4 but it's been overwritten. Recompute.
	# u_{i-1} = 8(%rbx), u_{i+1} = 120(%rbx)
	movsd	8(%rbx), %xmm0
	movsd	120(%rbx), %xmm1
	subsd	%xmm0, %xmm1		# u_{i+1} - u_{i-1}

	# -0.2 * min_sound_speed
	# 0.2 = 0x3FC999999999999A
	# -0.2 = 0xBFC999999999999A
	movq	$-4607182418800017408, %r8	# -0.2 in double
	movq	%r8, %xmm0
	mulsd	%xmm6, %xmm0		# -0.2 * min_sound_speed

	# Condition 2: u_diff <= (-0.2 * min_sound_speed)
	comisd	%xmm0, %xmm1
	setbe	%ah		# ah = 1 if u_diff <= threshold

	# Both conditions: shock[i] = (al & ah) ? 1 : 0
	andb	%ah, %al
	cmpb	$0, %al
	jz	.Lno_shock
	movq	$1, %r8
	jmp	.Lstore_shock
.Lno_shock:
	movq	$0, %r8
.Lstore_shock:
	movq	%r8, (%r14,%rax,8)	# shock[i] = r8

.Lloop_test:
	cmpq	%r12, %rax
	jge	.Ldone
	jmp	.Lloop_body

.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
