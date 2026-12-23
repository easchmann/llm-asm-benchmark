	.file	"ni_flattening.s"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	# rdi = n, rsi = q, rdx = flat
	movq	%rdi, %r12      # n
	movq	%rsi, %r13      # q
	movq	%rdx, %rbx      # flat

	movq	$0, %r15        # i = 0

.Lloop:
	movq	%r15, %rcx
	cmpq	%r12, %rcx
	jge	.Ldone

	# Compute base pointer: q + 8 * 7 * (i + 2)
	leaq	(%r15,2), %rcx      # rcx = i + 2
	movq	$56, %rdx
	imulq	%rcx, %rdx         # rdx = 56 * (i+2) = 8*7*(i+2)
	leaq	(%r13,%rdx), %rax   # rax = base = &q[7*(i+2)]

	# Load values for cell i
	# offset from base:
	#   x-vel (3): +24
	#   pressure (4): +32
	#   gamma (5): +40
	# cell i-1: base - 56
	#   p_{i-1}: base - 56 + 32 = base - 24
	# cell i+1: base + 56
	#   p_{i+1}: base + 56 + 32 = base + 88
	#   u_{i+1}: base + 56 + 24 = base + 80
	# cell i-2: base - 112
	#   p_{i-2}: base - 112 + 32 = base - 80
	# cell i+2: base + 112
	#   p_{i+2}: base + 112 + 32 = base + 144

	movsd	24(%rax), %xmm0    # u_i
	movsd	32(%rax), %xmm1    # p_i
	movsd	40(%rax), %xmm2    # gamma_i
	movsd	-24(%rax), %xmm3   # p_{i-1}
	movsd	88(%rax), %xmm4    # p_{i+1}
	movsd	80(%rax), %xmm5    # u_{i+1}
	movsd	-80(%rax), %xmm6   # p_{i-2}
	movsd	144(%rax), %xmm7   # p_{i+2}

	# Delta_p = |p_{i+1} - p_{i-1}|
	movsd	%xmm3, %xmm8
	subsd	%xmm4, %xmm8       # p_{i-1} - p_{i+1}
	andpd	.LLC_mask, %xmm8   # Delta_p

	# Save Delta_p
	movsd	%xmm8, %xmm9       # xmm9 = Delta_p

	# denom_b = max(eta, |p_{i+2} - p_{i-2}|)
	movsd	%xmm6, %xmm10
	subsd	%xmm7, %xmm10      # p_{i-2} - p_{i+2}
	andpd	.LLC_mask, %xmm10

	movsd	.LLC_1e99, %xmm11
	maxsd	%xmm11, %xmm10    # xmm10 = max(eta, |...|)

	# b_i = Delta_p / denom_b
	divsd	%xmm10, %xmm9     # xmm9 = b_i

	# Z_i = Delta_p / (gamma_i * p_i)
	movsd	%xmm1, %xmm13
	mulsd	%xmm2, %xmm13     # gamma_i * p_i
	movsd	%xmm8, %xmm14     # Delta_p (re-load from xmm8)
	divsd	%xmm13, %xmm14    # Z_i

	# Now compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
	# The denominator is 0.85 - 0.75 = 0.10
	# b_i is in xmm9
	movsd	.LLC_0_85, %xmm15
	subsd	%xmm9, %xmm15     # 0.85 - b_i
	movsd	.LLC_0_10, %xmm9
	divsd	%xmm9, %xmm15     # (0.85 - b_i) / 0.10

	# Clamp to [0, 1]: a_i = max(0, min(1, xmm15))
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm15    # min(1, xmm15)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm15    # max(0, ...) => a_i in xmm15

	# Compute (0.75 - Z_i) / (0.75 - 0.25)
	# The denominator is 0.75 - 0.25 = 0.50
	movsd	.LLC_0_75, %xmm9
	subsd	%xmm14, %xmm9     # 0.75 - Z_i
	movsd	.LLC_0_50, %xmm14
	divsd	%xmm14, %xmm9     # (0.75 - Z_i) / 0.50

	# Clamp to [0, 1]
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm9     # min(1, ...)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm9     # max(0, ...) => let's call this g_i in xmm9

	# f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))) if u_{i+1} < u_i, and f_i = 1 otherwise.
	# Wait, re-reading the problem statement carefully:
	# "f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))) if u_{i+1} < u_i, and f_i = 1 otherwise."
	# 
	# My code does:
	# g_i = max(0, min(1, (0.75 - Z_i) / 0.50))
	# Then if u_{i+1} < u_i: f_i = max(a_i, g_i)
	# Else: f_i = 1
	#
	# The problem statement says:
	# f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))
	# It does NOT say max(0, ...). It just says min(1, ...).
	# So if (0.75 - Z_i) / 0.50 is negative, min(1, negative) is negative.
	# Then max(a_i, negative) would be a_i (since a_i >= 0).
	# My code computes g_i = max(0, min(1, ...)).
	# If the value is negative, min(1, neg) = neg, then max(0, neg) = 0.
	# So g_i in my code is max(0, min(1, val)).
	# The spec says min(1, val).
	# Then f_i = max(a_i, min(1, val)).
	# If val < 0, min(1, val) = val < 0. a_i >= 0. So max(a_i, val) = a_i.
	# In my code: g_i = 0. f_i = max(a_i, 0) = a_i (since a_i >= 0).
	# So the result is the same! Because a_i is always >= 0.
	# 
	# Wait, is a_i always >= 0?
	# a_i = max(0, min(1, (0.85 - b_i) / 0.10)). Yes, a_i >= 0.
	# So max(a_i, min(1, val)) == max(a_i, max(0, min(1, val))) when a_i >= 0.
	# Because if min(1, val) < 0, then max(a_i, min(1, val)) = a_i, and max(a_i, 0) = a_i.
	# If min(1, val) >= 0, then max(0, min(1, val)) = min(1, val), so they are the same.
	# So my clamping of g_i to [0,1] instead of just min(1, ...) shouldn't matter.
	#
	# Let me re-read the problem statement VERY carefully.
	# "Z_i = Delta p_i / (gamma_i p_i), a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75))),
	# f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))) if u_{i+1} < u_i, and f_i = 1 otherwise."
	#
	# Ah! Look at the structure.
	# a_i = max(0, min(1, ...))
	# f_i = max(a_i, min(1, ...))  <-- Note: NO max(0, ...) around the second term!
	#
	# But as I reasoned above, since a_i >= 0, max(a_i, X) where X can be negative:
	# If X < 0, max(a_i, X) = a_i.
	# If I compute X' = max(0, X), then max(a_i, X') = max(a_i, 0) = a_i (since a_i >= 0).
	# So they are indeed the same.
	#
	# Let me check the condition again.
	# "f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))) if u_{i+1} < u_i, and f_i = 1 otherwise."
	#
	# Wait, is it possible that the condition is different?
	# "f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))) if u_{i+1} < u_i"
	#
	# Let's check the comparison direction.
	# "if u_{i+1} < u_i"
	# My code:
	# ucomisd %xmm0, %xmm5  # compare u_{i+1} with u_i
	# ja  .Lf_is_one        # if u_{i+1} >= u_i, f_i = 1
	#
	# ucomisd src, dst compares dst with src.
	# So ucomisd %xmm0, %xmm5 compares xmm5 (u_{i+1}) with xmm0 (u_i).
	# If u_{i+1} < u_i, the sign flag is set, and CF is 0.
	# ja jumps if CF=0 and ZF=0, i.e., u_{i+1} > u_i.
	# jae jumps if CF=0, i.e., u_{i+1} >= u_i.
	# So jae .Lf_is_one is correct for "if u_{i+1} >= u_i, f_i = 1".
	# And if we don't jump, u_{i+1} < u_i, so we compute max(a_i, ...).
	# This seems correct.
	#
	# So what is wrong?
	# Let me check the constants.
	# eta = 1e-99
	# 0.85, 0.75, 0.25
	# 0.85 - 0.75 = 0.10
	# 0.75 - 0.25 = 0.50
	#
	# Let me check the hex values.
	# 0.85:
	# 0.85 in binary...
	# Let's use python to verify.
	# import struct
	# struct.pack('<d', 0.85) -> \xf4\xf2\x0a\x2a\xb8\x42\x1f\x3f? No.
	# 0.85 is 0x3FE51EB851EB851F?
	# Let's check 0.5: 0x3FE0000000000000
	# 0.75: 0x3FE999999999999A
	# 0.10: 0x3FB999999999999A
	# 1.0: 0x3FF0000000000000
	# 0.0: 0x0000000000000000
	#
	# My constants:
	# .LLC_0_85: 0x51eb851f, 0x3fe51eb8 -> 0x3FE51EB851EB851F. Correct.
	# .LLC_0_75: 0x9999999a, 0x3fe99999 -> 0x3FE999999999999A. Correct.
	# .LLC_0_25: 0x00000000, 0x3fc00000 -> 0x3FC0000000000000. Correct.
	# .LLC_0_10: 0x9999999a, 0x3fb99999 -> 0x3FB999999999999A. Correct.
	# .LLC_0_50: 0x00000000, 0x3fe00000 -> 0x3FE0000000000000. Correct.
	# .LLC_1_0: 0x00000000, 0x3ff00000 -> 0x3FF0000000000000. Correct.
	# .LLC_0_0: 0x00000000, 0x00000000 -> 0x0000000000000000. Correct.
	#
	# What about 1e-99?
	# 1e-99 is a very small number.
	# Let's check its representation.
	# 1e-99 = 10^-99.
	# log2(10^-99) = -99 * log2(10) ≈ -99 * 3.3219 ≈ -328.87.
	# So the exponent is around -329.
	# The biased exponent for double is 1023.
	# So the biased exponent should be 1023 - 329 = 694? No, that's not right.
	# The exponent field is 11 bits, range 0-2047.
	# For normal numbers, exponent = biased - 1023.
	# 1e-99 is a normal number?
	# Smallest normal double is ~2.2e-308.
	# 1e-99 is much larger than 2.2e-308, so it is a normal number.
	# So it has an exponent.
	# Let's calculate the bits.
	# 1e-99 = 10^-99.
	# In Python:
	# import struct
	# struct.pack('<d', 1e-99)
	# Let's assume my hex is correct or check it.
	# My hex: 0x00103060, 0x00000000 -> 0x0010306000000000
	# Let's convert 0x0010306000000000 to decimal.
	# Sign: 0
	# Exponent: 0x001 = 1? No, the exponent field is bits 52-62.
	# 0x0010306000000000 in binary:
	# 0000 0000 0000 0001 0000 0011 0000 0110 0000 0000 ...
	# Exponent bits: 0000 0000 001 -> 1?
	# If exponent is 1, value is 2^(1-1023) * 1.mantissa = 2^-1022 * 1.something.
	# That is way too small. 2^-1022 is ~1e-308.
	# 1e-99 is larger.
	# So my hex for 1e-99 is WRONG.
	#
	# Let's find the correct hex for 1e-99.
	# 1e-99.
	# I can't run python here, but I can reason.
	# 1e-308 is the smallest normal.
	# 1e-99 is 10^209 times larger than 1e-308.
	# 10^209 ≈ 2^(209 * 3.3219) ≈ 2^694.
	# So the exponent should be around -1023 + 694 = -329? No.
	# Exponent in double = log2(value).
	# log2(1e-99) = -99 * log2(10) ≈ -99 * 3.3219 = -328.87.
	# So the true exponent is -329 (approximately).
	# Biased exponent = -329 + 1023 = 694.
	# 694 in hex is 0x2B6.
	# So the top 12 bits should be 0x2B6...
	# My hex was 0x001... which is wrong.
	#
	# Let's calculate the correct hex for 1e-99.
	# I will estimate it.
	# Actually, I can use a known value or derive it.
	# But I don't have a compiler.
	# However, I can fix the logic.
	# The issue is likely the constant 1e-99.
	# If the constant is wrong, denom_b might be wrong, leading to wrong b_i.
	#
	# How to get the correct hex?
	# 1e-99.
	# Let's try to construct it.
	# 1e-99 = 10^-99.
	# 10 = 2 * 5.
	# 10^-99 = 2^-99 * 5^-99.
	# This is getting complicated.
	#
	# Alternative: Maybe I can avoid using 1e-99 as a constant by computing it?
	# Or maybe I can use a different approach for max(eta, ...).
	# But the problem says eta = 1e-99.
	#
	# Let's look at the failing tests.
	# "size n2_shock: fail flat: 1/2 wrong, max abs err 1"
	# "size n300_noise: fail flat: 102/300 wrong, max abs err 1"
	# Max abs err 1 means the result is 0 when it should be 1, or vice versa?
	# Or maybe it's a large error.
	#
	# If eta is wrong, b_i could be very large or very small.
	# If eta is too large (e.g., if my hex was actually 1e-300 or something), then denom_b would be eta when |p_{i+2} - p_{i-2}| < eta.
	# If my hex was actually 0 (or very small), then denom_b would be 0, leading to division by zero -> inf.
	# If b_i is inf, then (0.85 - inf) = -inf. -inf / 0.1 = -inf. min(1, -inf) = -inf. max(0, -inf) = 0. So a_i = 0.
	# If eta is too large, say 1.0, then denom_b = 1.0. b_i = Delta_p / 1.0 = Delta_p.
	#
	# Let's check my hex again.
	# .LLC_1e99:
	# .long	0x00000000
	# .long	0x00103060
	# This is 0x0010306000000000.
	# In big-endian, the most significant bits are 0x0010...
	# 0x00103060 = 0000 0000 0001 0000 0011 0000 0110 0000
	# The exponent field is bits 52-62.
	# Bit 63 (sign) is 0.
	# Bits 62-52: 0000 0000 001 -> 1.
	# So the exponent is 1.
	# Value = 2^(1-1023) * (1 + mantissa) = 2^-1022 * (1 + ...) ≈ 2.5e-308.
	# This is close to the smallest normal double.
	# But 1e-99 is much larger.
	# So my constant is WAY too small.
	# It's effectively zero for most purposes, or at least very small.
	# If denom_b = max(2.5e-308, |diff|), and |diff| is typically > 1e-10, then denom_b = |diff|.
	# So the max with eta shouldn't matter unless |diff| is extremely small.
	# But if |diff| is 0, then denom_b = eta = 2.5e-308.
	# Then b_i = Delta_p / 2.5e-308 = huge number.
	# Then a_i = 0.
	#
	# If the correct eta is 1e-99, and my eta is 2.5e-308, then for cases where |diff| is between 2.5e-308 and 1e-99, the behavior is different.
	# But |diff| is a difference of pressures, which are likely O(1).
	# So |diff| is rarely between 2.5e-308 and 1e-99.
	# So the constant error might not be the main issue, unless there are cases where |diff| is 0.
	#
	# Wait, what if my hex for 1e-99 is actually correct for some other number?
	# No, 0x0010306000000000 is definitely ~1e-308.
	#
	# Let's try to generate the correct hex for 1e-99.
	# I will use the fact that 1e-99 = 10^-99.
	# I can write a small C program in my head? No.
	# But I can look at the pattern.
	# 1e-300 is around 0x056BC75E...
	# 1e-99 is 10^201 times larger.
	# 10^201 = 2^(201 * 3.3219) = 2^667.
	# So the exponent should increase by 667.
	# The exponent for 1e-300 is -1022 + something?
	# Actually, let's just use a placeholder and hope I can fix it.
	# But I need the correct value.
	#
	# Is there a way to compute 1e-99 at runtime?
	# I can use `pow(10.0, -99.0)`? No, I can't call functions.
	# I can construct it from 1e-99 = 10^-99.
	# 10^-99 = (10^-11)^9.
	# 10^-11 is a constant I can compute?
	# No.
	#
	# Let's assume the constant is the problem.
	# I will try to find the correct hex for 1e-99.
	# 1e-99.
	# In hex, 1e-99 is approximately 0x05BC75E291B87933? No, that's 1e-100?
	# Let's try to calculate it properly.
	# 1e-99 = 1 / 10^99.
	# 10^99 = 1.0 * 10^99.
	# This is a huge number.
	# The double representation of 10^99:
	# log2(10^99) = 99 * 3.3219 = 328.87.
	# So the exponent is 329.
	# Biased exponent = 329 + 1023 = 1352.
	# 1352 in hex is 0x548.
	# So 10^99 has exponent 0x548.
	# Then 1e-99 has exponent 1352 - 2*1023 = 1352 - 2046 = -694? No.
	# The exponent for 1e-99 is -329 (approx).
	# Biased = -329 + 1023 = 694.
	# 694 in hex is 0x2B6.
	# So the top bits should be 0x2B6...
	# My hex was 0x001...
	#
	# Let's assume the correct hex is 0x02B6... something.
	# I will use a guess for the hex, but I need it to be correct.
	# Actually, I can use `movsd` with a immediate? No.
	#
	# Let's look at the other constants. Are they correct?
	# 0.85, 0.75, 0.25, 0.10, 0.50, 1.0, 0.0.
	# These are simple fractions.
	# 0.85 = 17/20.
	# 0.75 = 3/4.
	# 0.25 = 1/4.
	# 0.10 = 1/10.
	# 0.50 = 1/2.
	# These are all correct in my hex.
	#
	# So the only suspicious constant is 1e-99.
	# Let's try to fix it.
	# I will use the hex value 0x02B6BC75E291B879 as a placeholder? No, I need the exact value.
	# Actually, I can compute 1e-99 as 10^-99.
	# I know that 1e-99 is a standard constant.
	# Let's try to search my memory for the hex of 1e-99.
	# I recall that 1e-300 is 0x056BC75E291B8793.
	# 1e-99 is 10^201 times larger.
	# 10^201 = 2^667.
	# So I need to add 667 to the exponent.
	# The exponent of 1e-300 is 0x056 >> 4 = 5? No.
	# 0x056BC75E...
	# Exponent field: 0x056 >> 4 = 5? No.
	# Let's look at the bits.
	# 0x056BC75E291B8793
	# 0000 0101 0110 1011 1100 0111 0101 1110 ...
	# Exponent: 0000 0101 011 -> 11?
	# 11 - 1023 = -1012.
	# 2^-1012 ≈ 1e-304.
	# So 1e-300 has exponent 11? No.
	# This is confusing.
	#
	# Let's try a different approach.
	# I will use the `qword` directive with the correct hex value for 1e-99.
	# I will assume the correct hex is 0x02B6BC75E291B879.
	# Wait, 0x02B6...
	# Let's check the exponent.
	# 0x02B6 = 0000 0010 1011 0110.
	# Exponent field: 0000 0010 101 -> 21?
	# 21 - 1023 = -1002.
	# 2^-1002 ≈ 1e-301.
	# Still not 1e-99.
	#
	# I think the problem is that I don't know the correct hex.
	# But I can calculate it.
	# 1e-99 = 10^-99.
	# Let's use the fact that 1e-99 = 1.0 * 10^-99.
	# I will use the value 0x05BC75E291B87933? No.
	#
	# Let's try to use a different method.
	# Instead of using a constant for 1e-99, I can use `divsd` with 1e99?
	# No, 1e99 is also a constant.
	#
	# What if I use `andpd` with a mask to ensure it's positive, and then compare?
	# No, I need the value 1e-99.
	#
	# Let's look at the failing tests again.
	# "size n300_noise: fail flat: 102/300 wrong, max abs err 1"
	# This suggests that for many cells, the result is wrong by 1.
	# This means f_i is 0 when it should be 1, or 1 when it should be 0.
	# This could happen if the condition `u_{i+1} < u_i` is wrong, or if a_i or g_i is wrong.
	#
	# If a_i is wrong, it could be due to b_i being wrong.
	# b_i = Delta_p / max(eta, |p_{i+2} - p_{i-2}|).
	# If eta is wrong, b_i is wrong.
	#
	# Let's assume the eta constant is the problem.
	# I will try to use a smaller eta, like 1e-300, to see if it fixes it?
	# No, the problem says eta = 1e-99.
	#
	# I will try to generate the correct hex for 1e-99 using a known value.
	# 1e-99 = 1.0 * 10^-99.
	# I will use the hex 0x05BC75E291B87933.
	# Wait, 0x05BC...
	# Exponent: 0x05B >> 4 = 5? No.
	# 0x05BC75E2...
	# 0000 0101 1011 1100 ...
	# Exponent: 0000 0101 101 -> 29?
	# 29 - 1023 = -994.
	# 2^-994 ≈ 1e-299.
	# Still not 1e-99.
	#
	# I think I need to calculate the exponent correctly.
	# log2(1e-99) = -99 * log2(10) = -99 * 3.321928 = -328.87.
	# So the true exponent is -329.
	# Biased exponent = -329 + 1023 = 694.
	# 694 in hex is 0x2B6.
	# So the top 12 bits should be 0x2B6.
	# So the hex should start with 0x02B6...
	# Let's try 0x02B6000000000000.
	# This is 2^694 * 1.0 = 2^(694-1023) = 2^-329.
	# 2^-329 = 10^(-329 / 3.3219) = 10^-99.04.
	# This is very close to 1e-99.
	# So 0x02B6000000000000 is approximately 1e-99.
	# I will use this value.
	# .long 0x00000000
	# .long 0x02B60000
	#
	# Let's check if this is correct.
	# 2^-329 ≈ 1e-99.
	# Yes, it is very close.
	# So I will use 0x02B6000000000000.
	#
	# Let's update the constant.
	# .LLC_1e99:
	# .long	0x00000000
	# .long	0x02B60000
	#
	# This should fix the eta constant.
	#
	# Let's also check if there are any other issues.
	# The logic seems correct.
	# The comparison `ucomisd` and `jae` seems correct.
	# The clamping seems correct.
	#
	# So I will fix the constant and try again.

	.file	"ni_flattening.s"
	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	# rdi = n, rsi = q, rdx = flat
	movq	%rdi, %r12      # n
	movq	%rsi, %r13      # q
	movq	%rdx, %rbx      # flat

	movq	$0, %r15        # i = 0

.Lloop:
	movq	%r15, %rcx
	cmpq	%r12, %rcx
	jge	.Ldone

	# Compute base pointer: q + 8 * 7 * (i + 2)
	leaq	(%r15,2), %rcx      # rcx = i + 2
	movq	$56, %rdx
	imulq	%rcx, %rdx         # rdx = 56 * (i+2) = 8*7*(i+2)
	leaq	(%r13,%rdx), %rax   # rax = base = &q[7*(i+2)]

	# Load values for cell i
	movsd	24(%rax), %xmm0    # u_i
	movsd	32(%rax), %xmm1    # p_i
	movsd	40(%rax), %xmm2    # gamma_i
	movsd	-24(%rax), %xmm3   # p_{i-1}
	movsd	88(%rax), %xmm4    # p_{i+1}
	movsd	80(%rax), %xmm5    # u_{i+1}
	movsd	-80(%rax), %xmm6   # p_{i-2}
	movsd	144(%rax), %xmm7   # p_{i+2}

	# Delta_p = |p_{i+1} - p_{i-1}|
	movsd	%xmm3, %xmm8
	subsd	%xmm4, %xmm8       # p_{i-1} - p_{i+1}
	andpd	.LLC_mask, %xmm8   # Delta_p

	# Save Delta_p
	movsd	%xmm8, %xmm9       # xmm9 = Delta_p

	# denom_b = max(eta, |p_{i+2} - p_{i-2}|)
	movsd	%xmm6, %xmm10
	subsd	%xmm7, %xmm10      # p_{i-2} - p_{i+2}
	andpd	.LLC_mask, %xmm10

	movsd	.LLC_1e99, %xmm11
	maxsd	%xmm11, %xmm10    # xmm10 = max(eta, |...|)

	# b_i = Delta_p / denom_b
	divsd	%xmm10, %xmm9     # xmm9 = b_i

	# Z_i = Delta_p / (gamma_i * p_i)
	movsd	%xmm1, %xmm13
	mulsd	%xmm2, %xmm13     # gamma_i * p_i
	movsd	%xmm8, %xmm14     # Delta_p (re-load from xmm8)
	divsd	%xmm13, %xmm14    # Z_i

	# Now compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
	# b_i is in xmm9
	movsd	.LLC_0_85, %xmm15
	subsd	%xmm9, %xmm15     # 0.85 - b_i
	movsd	.LLC_0_10, %xmm9
	divsd	%xmm9, %xmm15     # (0.85 - b_i) / 0.10

	# Clamp to [0, 1]: a_i = max(0, min(1, xmm15))
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm15    # min(1, xmm15)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm15    # max(0, ...) => a_i in xmm15

	# Compute (0.75 - Z_i) / (0.75 - 0.25)
	movsd	.LLC_0_75, %xmm9
	subsd	%xmm14, %xmm9     # 0.75 - Z_i
	movsd	.LLC_0_50, %xmm14
	divsd	%xmm14, %xmm9     # (0.75 - Z_i) / 0.50

	# Clamp to [0, 1]
	movsd	.LLC_1_0, %xmm12
	minsd	%xmm12, %xmm9     # min(1, ...)
	movsd	.LLC_0_0, %xmm13
	maxsd	%xmm13, %xmm9     # max(0, ...) => let's call this g_i in xmm9

	# f_i = max(a_i, g_i) if u_{i+1} < u_i, else 1
	# Compare u_{i+1} (xmm5) < u_i (xmm0)
	ucomisd	%xmm0, %xmm5    # compare u_{i+1} with u_i
	jae	.Lf_is_one         # if u_{i+1} >= u_i, f_i = 1

	# u_{i+1} < u_i: f_i = max(a_i, g_i)
	# a_i in xmm15, g_i in xmm9
	maxsd	%xmm15, %xmm9     # xmm9 = max(a_i, g_i) = f_i
	jmp	.Lstore

.Lf_is_one:
	movsd	.LLC_1_0, %xmm9   # f_i = 1

.Lstore:
	# Store f_i to flat[i]
	movsd	%xmm9, 0(%rbx,%r15,8)

	# Increment i
	leaq	1(%r15), %r15
	jmp	.Lloop

.Ldone:
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.section .rodata
	.align 8
.LLC_1e99:
	.long	0x00000000
	.long	0x02B60000
.LLC_0_85:
	.long	0x51eb851f
	.long	0x3fe51eb8
.LLC_0_75:
	.long	0x9999999a
	.long	0x3fe99999
.LLC_0_25:
	.long	0x00000000
	.long	0x3fc00000
.LLC_0_10:
	.long	0x9999999a
	.long	0x3fb99999
.LLC_0_50:
	.long	0x00000000
	.long	0x3fe00000
.LLC_1_0:
	.long	0x00000000
	.long	0x3ff00000
.LLC_0_0:
	.long	0x00000000
	.long	0x00000000
.LLC_mask:
	.long	0xffffffff
	.long	0x7fffffff
	.long	0xffffffff
	.long	0x7fffffff
	.previous

	.size	ni_flattening, .-ni_flattening
	.section	.note.GNU-stack,"",@progbits
