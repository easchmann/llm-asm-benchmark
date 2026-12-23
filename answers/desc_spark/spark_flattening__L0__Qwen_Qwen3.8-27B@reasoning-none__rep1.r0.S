	.file	"spark_flattening.S"
	.text
	.globl spark_flattening
	.type spark_flattening, @function

spark_flattening:
# void spark_flattening(long n, const double *q, double *flat)
# System V: rdi = n, rsi = q, rdx = flat
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n
	# rsi = q
	# rdx = flat
	movq	%rdi, %r15		# n saved in r15
	movq	%rsi, %r12		# q saved in r12
	movq	%rdx, %r13		# flat saved in r13

	# Load constants
	# 1e-99 as double: 1e-99 = 1.0e-99
	# Let's use a constant in the rodata section
	movsd	.LC_1e99, %xmm0	# 1e-99
	movsd	.LC_1_0, %xmm1		# 1.0
	movsd	.LC_0_85, %xmm2		# 0.85
	movsd	.LC_0_75, %xmm3		# 0.75
	movsd	.LC_0_25, %xmm4		# 0.25

	# We need to loop over i = 0 to n-1
	# For each i, inner loop ii = i-1 to i+1
	#
	# Q(i, v) = q[7*(i+3)+v]
	#
	# Let's set up the outer loop
	# r14 will be the loop counter i (starting at 0)
	# Actually, let's use a counter from n down to 0

	movq	$0, %r14		# i = 0

outer_loop:
	cmpq	%r15, %r14
	jge	.end_outer		# if i >= n, done

	# For this i, compute m = 1.0
	movsd	.LC_1_0, %xmm1	# m = 1.0

	# Inner loop: ii = i-1, i, i+1
	# We'll unroll the 3 iterations of the inner loop

	# Helper: compute f for a given ii, then m = min(m, f)
	# We'll do this for ii = i-1, ii = i, ii = i+1

	# Let's define a helper that takes ii in a register and updates m in xmm1
	# For clarity, I'll inline the computation for each ii

	# For ii, we need:
	# dp = Q(ii+1, PRES) - Q(ii-1, PRES)
	# dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
	# ad = abs(dp), ad2 = abs(dp2)
	# beta = ad / max(ad2, 1e-99)
	# z = ad / (Q(ii, GAMC) * Q(ii, PRES))
	# f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.10
	# f = min(f, 1.0), f = max(f, 0.0)
	# if Q(ii+1, VELX) < Q(ii-1, VELX):
	#     fz = (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50
	#     fz = min(fz, 1.0)
	#     f = min(f, fz)
	# else:
	#     f = 1.0
	# m = min(m, f)

	# Let's compute for ii = i-1 first
	# ii = i - 1
	# ii + 3 = i + 2
	# Q(ii+1, PRES) = Q(i, PRES) = q[7*(i+3)+4]
	# Q(ii-1, PRES) = Q(i-2, PRES) = q[7*(i+1)+4]
	# Q(ii+2, PRES) = Q(i+1, PRES) = q[7*(i+4)+4]
	# Q(ii-2, PRES) = Q(i-3, PRES) = q[7*i+4]
	# Q(ii, GAMC) = Q(i-1, GAMC) = q[7*(i+2)+5]
	# Q(ii, PRES) = Q(i-1, PRES) = q[7*(i+2)+4]
	# Q(ii+1, VELX) = Q(i, VELX) = q[7*(i+3)+1]
	# Q(ii-1, VELX) = Q(i-2, VELX) = q[7*(i+1)+1]

	# Base address for cell index j (0-based in q array, where cell k is at q[7*(k+3)])
	# For cell number c (in the -3 to n+2 range), address = r12 + 7*(c+3)*8 = r12 + 56*(c+3)
	# But it's easier to think in terms of the linear index in the q array.
	# q_idx(c, v) = 7*(c+3) + v

	# Let's use r14 = i
	# For ii = i-1:
	#   c = ii = i-1
	#   c+3 = i+2
	#   Q(ii+1, PRES): c' = ii+1 = i, c'+3 = i+3, idx = 7*(i+3)+4
	#   Q(ii-1, PRES): c' = ii-1 = i-2, c'+3 = i+1, idx = 7*(i+1)+4
	#   Q(ii+2, PRES): c' = ii+2 = i+1, c'+3 = i+4, idx = 7*(i+4)+4
	#   Q(ii-2, PRES): c' = ii-2 = i-3, c'+3 = i, idx = 7*i+4
	#   Q(ii, GAMC):   c' = ii = i-1, c'+3 = i+2, idx = 7*(i+2)+5
	#   Q(ii, PRES):   c' = ii = i-1, c'+3 = i+2, idx = 7*(i+2)+4
	#   Q(ii+1, VELX): c' = ii+1 = i, c'+3 = i+3, idx = 7*(i+3)+1
	#   Q(ii-1, VELX): c' = ii-1 = i-2, c'+3 = i+1, idx = 7*(i+1)+1

	# Compute addresses using r12 (q pointer) and r14 (i)
	# Let's precompute 56*i = 8*7*i for the base offset
	# Actually, let's just compute each index

	# For ii = i-1:
	# Load values
	movq	%r14, %rax		# rax = i
	movq	%rax, %rbx		# rbx = i (temp)

	# Q(ii+1, PRES) = q[7*(i+3)+4] -> offset = 7*(i+3)*8 + 4*8 = 56*(i+3) + 32
	# Let's compute: 56*(i+3) = 56*i + 168
	movq	%rax, %r8
	imulq	$56, %r8		# r8 = 56*i
	addq	$168, %r8		# r8 = 56*(i+3)
	addq	$32, %r8		# r8 = 56*(i+3) + 32 = offset for Q(i, PRES)
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(ii+1, PRES) = Q(i, PRES)

	# Q(ii-1, PRES) = q[7*(i+1)+4] -> offset = 56*(i+1) + 32
	movq	%rax, %r8
	imulq	$56, %r8		# r8 = 56*i
	addq	$56, %r8		# r8 = 56*(i+1)
	addq	$32, %r8		# r8 = 56*(i+1) + 32 = offset for Q(i-2, PRES)
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(ii-1, PRES) = Q(i-2, PRES)

	# dp = Q(ii+1, PRES) - Q(ii-1, PRES)
	subsd	%xmm6, %xmm5		# xmm5 = dp

	# Q(ii+2, PRES) = q[7*(i+4)+4] -> offset = 56*(i+4) + 32
	movq	%rax, %r8
	imulq	$56, %r8		# r8 = 56*i
	addq	$224, %r8		# r8 = 56*(i+4)
	addq	$32, %r8		# r8 = 56*(i+4) + 32 = offset for Q(i+1, PRES)
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(ii+2, PRES) = Q(i+1, PRES)

	# Q(ii-2, PRES) = q[7*i+4] -> offset = 56*i + 32
	movq	%rax, %r8
	imulq	$56, %r8		# r8 = 56*i
	addq	$32, %r8		# r8 = 56*i + 32 = offset for Q(i-3, PRES)
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(ii-2, PRES) = Q(i-3, PRES)

	# dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
	subsd	%xmm6, %xmm5		# xmm5 = dp2

	# Now we have dp in... wait, I overwrote xmm5. Let me reorganize.
	# I need to keep dp and dp2 separate. Let me use different registers.
	# Let me redo this more carefully.

	# For ii = i-1:
	# Load all needed values first

	# Q(ii+1, PRES) = Q(i, PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$168+32, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i, PRES)

	# Q(ii-1, PRES) = Q(i-2, PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$56+32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-2, PRES)

	# dp = xmm5 - xmm6
	movsd	%xmm5, %xmm7		# save dp components
	subsd	%xmm6, %xmm7		# xmm7 = dp

	# Q(ii+2, PRES) = Q(i+1, PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$224+32, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i+1, PRES)

	# Q(ii-2, PRES) = Q(i-3, PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-3, PRES)

	# dp2 = xmm5 - xmm6
	subsd	%xmm6, %xmm5		# xmm5 = dp2

	# ad = abs(dp) = abs(xmm7)
	andpd	.LC_0x7FFFFFFF, %xmm7	# xmm7 = ad (clear sign bit)

	# ad2 = abs(dp2) = abs(xmm5)
	andpd	.LC_0x7FFFFFFF, %xmm5	# xmm5 = ad2

	# denom = max(ad2, 1e-99)
	# Compare ad2 with 1e-99
	# We need: if ad2 > 1e-99 then denom = ad2 else denom = 1e-99
	# Using comisd and cmov

	movsd	.LC_1e99, %xmm8		# xmm8 = 1e-99
	comisd	%xmm8, %xmm5		# compare xmm5 (ad2) with xmm8 (1e-99)
	jbe	.Ldenom_small_ii0
	movsd	%xmm5, %xmm8		# denom = ad2
	jmp	.Ldenom_done_ii0
.Ldenom_small_ii0:
	# denom = 1e-99 (already in xmm8)
.Ldenom_done_ii0:
	# beta = ad / denom = xmm7 / xmm8
	divsd	%xmm8, %xmm7		# xmm7 = beta

	# Q(ii, GAMC) = Q(i-1, GAMC)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$112+40, %r8		# 56*(i+2) + 5*8 = 56*i+112+40 = 56*i+152
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i-1, GAMC)

	# Q(ii, PRES) = Q(i-1, PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$112+32, %r8		# 56*(i+2) + 4*8 = 56*i+112+32 = 56*i+144
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-1, PRES)

	# z = ad / (GAMC * PRES) = xmm7_old / (xmm5 * xmm6)
	# Wait, xmm7 now holds beta. I need ad. Let me save ad earlier.
	# This is getting messy. Let me restructure with more registers.

	# Let me start over with a cleaner approach using more registers.
	# I'll write a helper subroutine-like block, but since I can't call, I'll inline.

	# Actually, let me use a different strategy: compute everything for one ii, 
	# then do it for the next. I'll be more careful with register allocation.

	# Clear state and redo for ii = i-1
	# I'll use:
	# xmm5: temp1
	# xmm6: temp2
	# xmm7: temp3
	# xmm8: temp4
	# xmm9: temp5
	# xmm10: temp6
	# xmm11: temp7
	# xmm12: temp8
	# xmm13: temp9
	# xmm14: temp10
	# xmm15: temp11

	# For ii = i-1 (where i is in r14):
	# 
	# Step 1: Load and compute dp, dp2
	# Q(ii+1, PRES) = Q(i, PRES): offset = 56*(i+3) + 32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8		# r8 = 56*i + 168
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i, PRES)

	# Q(ii-1, PRES) = Q(i-2, PRES): offset = 56*(i+1) + 32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	56(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-2, PRES)

	subsd	%xmm6, %xmm5		# xmm5 = dp

	# Q(ii+2, PRES) = Q(i+1, PRES): offset = 56*(i+4) + 32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm7	# xmm7 = Q(i+1, PRES)

	# Q(ii-2, PRES) = Q(i-3, PRES): offset = 56*i + 32
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm8	# xmm8 = Q(i-3, PRES)

	subsd	%xmm8, %xmm7		# xmm7 = dp2

	# ad = abs(dp), ad2 = abs(dp2)
	andpd	.LC_0x7FFFFFFF, %xmm5	# xmm5 = ad
	andpd	.LC_0x7FFFFFFF, %xmm7	# xmm7 = ad2

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9		# xmm9 = 1e-99
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_small_1
	movsd	%xmm7, %xmm9
.Ldenom_small_1:
	# beta = ad / denom
	divsd	%xmm9, %xmm5		# xmm5 = beta

	# z = ad_old / (GAMC * PRES)
	# We need ad again. Let me reload it or save it.
	# ad was in xmm5 before division. Let me save it.
	# Actually, I can compute ad from dp... but I overwrote dp.
	# Let me save ad before the division.

	# Restart with proper saving:
	# xmm5 = ad, xmm7 = ad2 (after abs)
	# Save ad: movsd xmm5, xmm10
	movsd	%xmm5, %xmm10		# xmm10 = ad

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_small_2
	movsd	%xmm7, %xmm9
.Ldenom_small_2:
	# beta = ad / denom
	divsd	%xmm9, %xmm10		# xmm10 = beta

	# Load GAMC and PRES for ii
	# Q(ii, GAMC) = Q(i-1, GAMC): offset = 56*(i+2) + 40
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$40, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i-1, GAMC)

	# Q(ii, PRES) = Q(i-1, PRES): offset = 56*(i+2) + 32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-1, PRES)

	# z = ad / (GAMC * PRES)
	mulsd	%xmm6, %xmm5		# xmm5 = GAMC * PRES
	divsd	%xmm5, %xmm7		# Wait, I need ad / (GAMC*PRES), and ad is in... 
	# I lost ad. Let me reload from xmm10? No, xmm10 is now beta.
	# I need to save ad somewhere. Let me use a different approach.

	# OK this is getting too complex to do inline without a lot of care.
	# Let me use a cleaner method: I'll compute everything step by step, 
	# being very careful with which register holds what.

	# Let me restart the entire computation for ii = i-1 with clear tracking:

	# Registers for this ii computation:
	# xmm5: dp (then ad)
	# xmm6: temp
	# xmm7: dp2 (then ad2)
	# xmm8: temp
	# xmm9: denom / 1e-99
	# xmm10: beta
	# xmm11: z numerator (ad)
	# xmm12: z denominator (GAMC*PRES) then z
	# xmm13: f
	# xmm14: fz
	# xmm15: temp

	# dp = Q(ii+1,PRES) - Q(ii-1,PRES)
	# Q(ii+1,PRES) where ii=i-1: Q(i,PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i,PRES)

	# Q(ii-1,PRES) where ii=i-1: Q(i-2,PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	56(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-2,PRES)

	subsd	%xmm6, %xmm5		# xmm5 = dp
	movsd	%xmm5, %xmm11		# xmm11 = ad (will clear sign later)
	andpd	.LC_0x7FFFFFFF, %xmm5	# xmm5 = ad

	# dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
	# Q(ii+2,PRES) where ii=i-1: Q(i+1,PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm7	# xmm7 = Q(i+1,PRES)

	# Q(ii-2,PRES) where ii=i-1: Q(i-3,PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm8	# xmm8 = Q(i-3,PRES)

	subsd	%xmm8, %xmm7		# xmm7 = dp2
	andpd	.LC_0x7FFFFFFF, %xmm7	# xmm7 = ad2

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_1
	movsd	%xmm7, %xmm9
.Ldenom_s_1:
	# beta = ad / denom
	movsd	%xmm5, %xmm10		# xmm10 = ad
	divsd	%xmm9, %xmm10		# xmm10 = beta

	# z = ad / (GAMC * PRES)
	# Load GAMC, PRES for ii=i-1
	# Q(ii,GAMC) = Q(i-1,GAMC): offset 56*(i+2)+40
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$40, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = GAMC

	# Q(ii,PRES) = Q(i-1,PRES): offset 56*(i+2)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = PRES

	mulsd	%xmm6, %xmm5		# xmm5 = GAMC * PRES
	movsd	%xmm7, %xmm12		# xmm12 = ad (we have it in xmm5... wait)
	# Actually ad is in xmm5 from before? No, I overwrote xmm5.
	# ad was in xmm5, then I used xmm5 for GAMC. Let me use xmm11 for ad.
	# I saved dp in xmm11, then took abs into xmm5. So xmm5 had ad.
	# But I overwrote xmm5. Let me just reload ad from the original dp.
	# Actually, I have dp in... I don't have it anymore.
	# Let me just compute ad again or save it properly.

	# I'll save ad in a register I don't overwrite.
	# Let me use xmm11 = ad throughout.
	# Going back: after "subsd xmm6, xmm5" giving dp, I do:
	# movsd xmm5, xmm11; andpd mask, xmm5 -> xmm5 = ad, xmm11 = dp
	# But I need ad = abs(dp). So:
	# movsd xmm5, xmm11  (xmm11 = dp)
	# andpd mask, xmm11  (xmm11 = ad)
	# and I can use xmm11 as ad going forward.

	# Let me redo from the top for ii=i-1 with this fix:

	# dp
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm5
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	56(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11	# xmm11 = ad

	# dp2
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm7
	movq	%r14, %r8
	imulq	$56, %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm8
	subsd	%xmm8, %xmm7
	andpd	.LC_0x7FFFFFFF, %xmm7	# xmm7 = ad2

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_1b
	movsd	%xmm7, %xmm9
.Ldenom_s_1b:
	# beta = ad / denom
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# xmm10 = beta

	# z = ad / (GAMC * PRES)
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$40, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = GAMC
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = PRES
	mulsd	%xmm6, %xmm5		# xmm5 = GAMC*PRES
	divsd	%xmm5, %xmm11		# xmm11 = z = ad/(GAMC*PRES)

	# f = (0.85 - beta) / 0.10
	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13		# xmm13 = 0.85 - beta
	movsd	.LC_0_10, %xmm14	# 0.10
	divsd	%xmm14, %xmm13		# xmm13 = f

	# f = min(f, 1.0)
	movsd	.LC_1_0, %xmm14
	maxsd	%xmm13, %xmm14		# xmm14 = max(f, 1.0)
	# We want min(f, 1.0): if f > 1.0, use 1.0, else use f
	# min(f,1) = 1.0 - max(1.0-f, 0) ... easier: 
	# if f >= 1.0, f = 1.0, else keep f
	# Use: f = min(f, 1.0)
	# I can do: movmax, but that gives max. 
	# min(a,b) = a if a<b else b. 
	# Let me just compare and conditional move.
	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_1
	movsd	%xmm14, %xmm13		# f = 1.0
.Lf_le_1_1:
	# f = max(f, 0.0)
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_1
	movsd	%xmm14, %xmm13		# f = 0.0
.Lf_ge_0_1:

	# Check if Q(ii+1,VELX) < Q(ii-1,VELX)
	# Q(ii+1,VELX) where ii=i-1: Q(i,VELX): offset 56*(i+3)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm5	# xmm5 = Q(i,VELX)

	# Q(ii-1,VELX) where ii=i-1: Q(i-2,VELX): offset 56*(i+1)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	56(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm6	# xmm6 = Q(i-2,VELX)

	comisd	%xmm6, %xmm5		# compare Q(i,VELX) with Q(i-2,VELX)
	jae	.Lvelx_ge_1		# if Q(i,VELX) >= Q(i-2,VELX), go to else

	# Q(ii+1,VELX) < Q(ii-1,VELX): compute fz
	# fz = (0.75 - z) / 0.50
	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14		# xmm14 = 0.75 - z
	movsd	.LC_0_50, %xmm5		# 0.50
	divsd	%xmm5, %xmm14		# xmm14 = fz

	# fz = min(fz, 1.0)
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_1
	movsd	%xmm5, %xmm14		# fz = 1.0
.Lfz_le_1_1:
	# f = min(f, fz)
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_1
	movsd	%xmm14, %xmm13		# f = fz
.Lf_le_fz_1:
	jmp	.Ldone_f_1

.Lvelx_ge_1:
	# f = 1.0
	movsd	.LC_1_0, %xmm13
.Ldone_f_1:
	# m = min(m, f)
	# m is in xmm1
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_1
	movsd	%xmm13, %xmm1		# m = f
.Lm_le_f_1:

	# Now do ii = i
	# For ii = i:
	# Q(ii+1,PRES) = Q(i+1,PRES): offset 56*(i+4)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii-1,PRES) = Q(i-1,PRES): offset 56*(i+2)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11	# ad

	# dp2
	# Q(ii+2,PRES) = Q(i+2,PRES): offset 56*(i+5)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	280(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm7
	# Q(ii-2,PRES) = Q(i-2,PRES): offset 56*(i+1)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	56(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm8
	subsd	%xmm8, %xmm7
	andpd	.LC_0x7FFFFFFF, %xmm7	# ad2

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_2b
	movsd	%xmm7, %xmm9
.Ldenom_s_2b:
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# beta

	# z
	# Q(ii,GAMC) = Q(i,GAMC): offset 56*(i+3)+40
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$40, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii,PRES) = Q(i,PRES): offset 56*(i+3)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm11		# z

	# f = (0.85 - beta) / 0.10
	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13
	movsd	.LC_0_10, %xmm14
	divsd	%xmm14, %xmm13

	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_2
	movsd	%xmm14, %xmm13
.Lf_le_1_2:
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_2
	movsd	%xmm14, %xmm13
.Lf_ge_0_2:

	# Q(ii+1,VELX) = Q(i+1,VELX): offset 56*(i+4)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii-1,VELX) = Q(i-1,VELX): offset 56*(i+2)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm6
	comisd	%xmm6, %xmm5
	jae	.Lvelx_ge_2

	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.LC_0_50, %xmm5
	divsd	%xmm5, %xmm14
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_2
	movsd	%xmm5, %xmm14
.Lfz_le_1_2:
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_2
	movsd	%xmm14, %xmm13
.Lf_le_fz_2:
	jmp	.Ldone_f_2
.Lvelx_ge_2:
	movsd	.LC_1_0, %xmm13
.Ldone_f_2:
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_2
	movsd	%xmm13, %xmm1
.Lm_le_f_2:

	# Now do ii = i+1
	# Q(ii+1,PRES) = Q(i+2,PRES): offset 56*(i+5)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	280(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii-1,PRES) = Q(i,PRES): offset 56*(i+3)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, %xmm11
	andpd	.LC_0x7FFFFFFF, %xmm11

	# dp2
	# Q(ii+2,PRES) = Q(i+3,PRES): offset 56*(i+6)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	336(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm7
	# Q(ii-2,PRES) = Q(i-1,PRES): offset 56*(i+2)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	112(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm8
	subsd	%xmm8, %xmm7
	andpd	.LC_0x7FFFFFFF, %xmm7

	movsd	.LC_1e99, %xmm9
	comisd	%xmm9, %xmm7
	jbe	.Ldenom_s_3b
	movsd	%xmm7, %xmm9
.Ldenom_s_3b:
	movsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10

	# z
	# Q(ii,GAMC) = Q(i+1,GAMC): offset 56*(i+4)+40
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$40, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii,PRES) = Q(i+1,PRES): offset 56*(i+4)+32
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	224(%r8), %r8
	addq	$32, %r8
	movsd	(%r12, %r8), %xmm6
	mulsd	%xmm6, %xmm5
	divsd	%xmm5, %xmm11

	movsd	.LC_0_85, %xmm13
	subsd	%xmm10, %xmm13
	movsd	.LC_0_10, %xmm14
	divsd	%xmm14, %xmm13

	movsd	.LC_1_0, %xmm14
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_1_3
	movsd	%xmm14, %xmm13
.Lf_le_1_3:
	movsd	.LC_0_0, %xmm14
	comisd	%xmm14, %xmm13
	jae	.Lf_ge_0_3
	movsd	%xmm14, %xmm13
.Lf_ge_0_3:

	# Q(ii+1,VELX) = Q(i+2,VELX): offset 56*(i+5)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	280(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm5
	# Q(ii-1,VELX) = Q(i,VELX): offset 56*(i+3)+8
	movq	%r14, %r8
	imulq	$56, %r8
	leaq	168(%r8), %r8
	addq	$8, %r8
	movsd	(%r12, %r8), %xmm6
	comisd	%xmm6, %xmm5
	jae	.Lvelx_ge_3

	movsd	.LC_0_75, %xmm14
	subsd	%xmm11, %xmm14
	movsd	.LC_0_50, %xmm5
	divsd	%xmm5, %xmm14
	movsd	.LC_1_0, %xmm5
	comisd	%xmm5, %xmm14
	jbe	.Lfz_le_1_3
	movsd	%xmm5, %xmm14
.Lfz_le_1_3:
	comisd	%xmm14, %xmm13
	jbe	.Lf_le_fz_3
	movsd	%xmm14, %xmm13
.Lf_le_fz_3:
	jmp	.Ldone_f_3
.Lvelx_ge_3:
	movsd	.LC_1_0, %xmm13
.Ldone_f_3:
	comisd	%xmm13, %xmm1
	jbe	.Lm_le_f_3
	movsd	%xmm13, %xmm1
.Lm_le_f_3:

	# Store m to flat[i]
	# flat[i] is at r13 + 8*i
	movq	%r14, %r8
	leaq	8(%r8), %r8		# r8 = 8*i... wait, leaq 8(%r8) = r8+8, not 8*r8
	# I need 8*i
	movq	%r14, %r8
	imulq	$8, %r8
	movsd	%xmm1, (%r13, %r8)

	# Increment i
	addq	$1, %r14
	jmp	outer_loop

.end_outer:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_flattening, .-spark_flattening

	.section .rodata
	.align 8
.LC_1e99:
	.long	1048225408		# 0x3E425F8C
	.long	0			# 1e-99 approx
.LC_1_0:
	.long	0
	.long	2047			# 1.0
.LC_0_85:
	.long	0			# 0.85
	.long	2039
.LC_0_75:
	.long	0
	.long	2031
.LC_0_25:
	.long	0
	.long	2007
.LC_0_0:
	.long	0
	.long	0
.LC_0x7FFFFFFF:
	.long	2147483647
	.long	2147483647
.LC_0_10:
	.long	0
	.long	1931
.LC_0_50:
	.long	0
	.long	2007

	.section .note.GNU-stack,"",@progbits
