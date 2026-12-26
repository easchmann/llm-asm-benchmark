# spark_weno - WENO-Z 5th order reconstruction
# System V calling convention, x86-64 Linux
# rdi = n, rsi = q, rdx = flat, rcx = smalldens, r8 = smallpres, r9 = qm, [rsp+8] = qp

	.text
	.globl spark_weno
	.type spark_weno, @function

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	subq	$16, %rsp

	# Save qp (7th arg) to rbx
	movq	[rbp+16], %rbx

	# r11 = n
	movq	%rdi, %r11
	# r10 = i (loop counter)
	movq	$0, %r10

.Lloop_start:
	cmpq	%r11, %r10
	jge	.Ldone

	# Load flat[i]
	leaq	(,%r10,8), %r12
	movsd	(%rdx,%r12), %xmm0	# xmm0 = flat[i]

	# Compute base offset for q: q + (i-2)*7*8 = q + (7*i - 14)*8 = q + 56*i - 112
	# Let's use r14 as base pointer to cell i-2's data (s0)
	# Cell i is at q + 7*(i+2)*8 = q + 56*i + 16
	# s0 (cell i-2) is at q + 56*i + 16 - 16 = q + 56*i
	# Actually, let's re-read: value v of cell i is q[7*(i+2)+v]
	# So cell i is at index 7*(i+2). 
	# s0 = cell i-2 -> index 7*(i-2+2) = 7*i
	# s1 = cell i-1 -> index 7*(i-1+2) = 7*i + 7
	# s2 = cell i   -> index 7*i + 14
	# s3 = cell i+1 -> index 7*i + 21
	# s4 = cell i+2 -> index 7*i + 28
	#
	# So the 5 consecutive cells start at q + 7*i*8 = q + 56*i
	# s0 is at offset 0, s1 at 56, s2 at 112, s3 at 168, s4 at 224 from q+56*i
	#
	# Let r14 = q + 56*i
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%rsi, %rax
	movq	%rax, %r14		# r14 = base of the 5 cells (start of s0)

	# r12 = qm + 7*i*8
	movq	%r9, %r12
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%rax, %r12		# r12 = qm + 56*i

	# r13 = qp + 7*i*8
	movq	%rbx, %r13
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%rax, %r13		# r13 = qp + 56*i

	# We will loop over v = 0 to 6
	# For each v, we need s0..s4 from q
	# s0 = *(r14 + 0 + v*8)
	# s1 = *(r14 + 56 + v*8)
	# s2 = *(r14 + 112 + v*8)
	# s3 = *(r14 + 168 + v*8)
	# s4 = *(r14 + 224 + v*8)
	#
	# We will use a sub-loop for v
	movq	$0, %r8		# v counter

.Lv_loop:
	cmpq	$7, %r8
	jge	.Lv_done

	# Calculate offset for variable v
	movq	%r8, %rax
	imulq	$8, %rax
	# r15 = r14 + v*8
	addq	%r14, %rax
	movq	%rax, %r15		# r15 = &s0

	# Load s0, s1, s2, s3, s4
	movsd	(%r15), %xmm1		# s0
	movsd	56(%r15), %xmm2		# s1
	movsd	112(%r15), %xmm3		# s2
	movsd	168(%r15), %xmm4		# s3
	movsd	224(%r15), %xmm5		# s4

	# --- Compute smoothness indicators ---
	
	# b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
	# term1 = s0 - 2*s1 + s2
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7		# xmm7 = s0 - 2*s1 + s2
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6		# xmm6 = 13/12 * term1^2
	
	# term2 = s0 - 4*s1 + 3*s2
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8		# xmm8 = s0 - 4*s1 + 3*s2
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7		# xmm7 = 1/4 * term2^2
	
	addsd	%xmm7, %xmm6		# xmm6 = b1

	# b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8		# xmm8 = s1 - 2*s2 + s3
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8		# xmm8 = s1 - s3
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	
	addsd	%xmm9, %xmm7		# xmm7 = b2

	# b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9		# xmm9 = s2 - 2*s3 + s4
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9		# xmm9 = 3*s2 - 4*s3 + s4
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	
	addsd	%xmm10, %xmm8		# xmm8 = b3

	# tau = |b1 - b3|
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9		# xmm9 = b1 - b3
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9		# xmm9 = tau

	# c1 = 1 + tau / (b1 + 1e-36)
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10		# xmm10 = c1

	# c2 = 1 + tau / (b2 + 1e-36)
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11		# xmm11 = c2

	# c3 = 1 + tau / (b3 + 1e-36)
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12		# xmm12 = c3

	# --- Right face ---
	# Weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13		# w1r
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14		# w2r
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15		# w3r

	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10		# sum
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15		# normalized weights

	# Candidates:
	# P1 = (2*s0 - 7*s1 + 11*s2) / 6
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10		# P1

	# P2 = (-s1 + 5*s2 + 2*s3) / 6
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm11		# -s1
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11		# P2

	# P3 = (2*s2 + 5*s3 - s4) / 6
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm13		# -s4
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12		# P3

	# Right = w1r*P1 + w2r*P2 + w3r*P3
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13		# w1r*P1
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14		# w2r*P2
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15		# w3r*P3
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13		# xmm13 = right_face_val

	# --- Left face ---
	# Weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14		# w1l
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15		# w2l
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10		# w3l

	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11		# sum
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10		# normalized weights

	# Candidates:
	# Q1 = (-s0 + 5*s1 + 2*s2) / 6
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm12		# -s0
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12		# Q1

	# Q2 = (2*s1 + 5*s2 - s3) / 6
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm14		# -s3
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13		# Q2

	# Q3 = (11*s2 - 7*s3 + 2*s4) / 6
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14		# Q3

	# Left = w1l*Q1 + w2l*Q2 + w3l*Q3
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15		# w1l*Q1
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10		# Wait, need to save w1l, w2l, w3l? No, they are in 14,15,10
	# Let's redo this carefully
	# w1l in xmm14, w2l in xmm15, w3l in xmm10
	# Q1 in xmm12, Q2 in xmm13, Q3 in xmm14 (overwritten!)
	# Problem: Q3 is in xmm14, but w1l is also in xmm14.
	# I need to be careful with register allocation.

	# Let's restart the left face calculation with better register usage
	# w1l, w2l, w3l are in xmm14, xmm15, xmm10
	# Q1 in xmm12, Q2 in xmm13, Q3 in xmm14 (conflict)
	
	# Let's store Q3 temporarily or reorder
	# Actually, Q3 was calculated into xmm14. But xmm14 holds w1l.
	# I will re-calculate Q3 into a free register, say xmm6
	# Or better, I will re-calculate the candidates after the weights are normalized.

	# Recalculate Q1, Q2, Q3 into xmm6, xmm7, xmm8
	# Q1 = (-s0 + 5*s1 + 2*s2) / 6
	movsd	%xmm1, %xmm6
	movq	%xmm6, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc5, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%.Lcinv6, %xmm6		# Q1

	# Q2 = (2*s1 + 5*s2 - s3) / 6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%.Lc5, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm4, %xmm8
	movq	%xmm8, %rax
	xorq	$0x8000000000000000, %rax
	movq	%rax, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%.Lcinv6, %xmm7		# Q2

	# Q3 = (11*s2 - 7*s3 + 2*s4) / 6
	movsd	%xmm3, %xmm8
	mulsd	%.Lc11, %xmm8
	movsd	%xmm4, %xmm9
	mulsd	%.Lc7, %xmm9
	subsd	%xmm9, %xmm8
	movsd	%xmm5, %xmm9
	mulsd	%.Lc2, %xmm9
	addsd	%xmm9, %xmm8
	mulsd	%.Lcinv6, %xmm8		# Q3

	# Left = w1l*Q1 + w2l*Q2 + w3l*Q3
	# w1l in xmm14, w2l in xmm15, w3l in xmm10
	# Q1 in xmm6, Q2 in xmm7, Q3 in xmm8
	movsd	%xmm14, %xmm9
	mulsd	%xmm6, %xmm9		# w1l*Q1
	movsd	%xmm15, %xmm10
	mulsd	%xmm7, %xmm10		# w2l*Q2
	movsd	%xmm10, %xmm11		# Save w3l*? No, w3l was in xmm10, but I used it as temp?
	# Wait, w3l was in xmm10. I just did movsd %xmm15, %xmm10. That overwrote w3l.
	# I need to preserve w3l.
	
	# Let's save w1l, w2l, w3l to memory or other registers before calculation.
	# w1l = xmm14, w2l = xmm15, w3l = xmm10
	movsd	%xmm10, %xmm9		# w3l -> xmm9
	movsd	%xmm14, %xmm10		# w1l -> xmm10
	movsd	%xmm15, %xmm11		# w2l -> xmm11
	
	# Now:
	# w1l in xmm10, w2l in xmm11, w3l in xmm9
	# Q1 in xmm6, Q2 in xmm7, Q3 in xmm8
	movsd	%xmm10, %xmm12
	mulsd	%xmm6, %xmm12		# w1l*Q1
	movsd	%xmm11, %xmm13
	mulsd	%xmm7, %xmm13		# w2l*Q2
	movsd	%xmm9, %xmm14
	mulsd	%xmm8, %xmm14		# w3l*Q3
	addsd	%xmm13, %xmm12
	addsd	%xmm14, %xmm12		# xmm12 = left_face_val

	# Mix with flat
	# right_mixed = flat * right + (1-flat) * s2
	movsd	%xmm13, %xmm9		# right
	mulsd	%xmm0, %xmm9		# flat * right
	movsd	%.Lc1, %xmm10
	subsd	%xmm0, %xmm10		# 1-flat
	movsd	%xmm3, %xmm11
	mulsd	%xmm11, %xmm10		# (1-flat) * s2
	addsd	%xmm10, %xmm9		# xmm9 = right_mixed

	# left_mixed = flat * left + (1-flat) * s2
	movsd	%xmm12, %xmm10		# left
	mulsd	%xmm0, %xmm10		# flat * left
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11		# 1-flat
	movsd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm11		# (1-flat) * s2
	addsd	%xmm11, %xmm10		# xmm10 = left_mixed

	# Check: (right_mixed - s2) * (s2 - left_mixed) <= 0
	movsd	%xmm9, %xmm11
	subsd	%xmm3, %xmm11		# right_mixed - s2
	movsd	%xmm3, %xmm12
	subsd	%xmm10, %xmm12		# s2 - left_mixed
	mulsd	%xmm12, %xmm11		# product
	comisd	%.Lc0, %xmm11
	jle	.Lboth_s2

	movsd	%xmm10, %xmm14		# left_mixed
	movsd	%xmm9, %xmm13		# right_mixed
	jmp	.Lstore_val

.Lboth_s2:
	movsd	%xmm3, %xmm13		# right = s2
	movsd	%xmm3, %xmm14		# left = s2

.Lstore_val:
	# Store to qm and qp
	# qm offset = v*8
	movq	%r8, %rax
	imulq	$8, %rax
	movsd	%xmm14, (%r12,%rax)		# qm[v] = left
	movsd	%xmm13, (%r13,%rax)		# qp[v] = right

	incq	%r8
	jmp	.Lv_loop

.Lv_done:
	incq	%r10
	jmp	.Lloop_start

.Ldone:
	# Apply floor to density (v=0) and pressure (v=4)
	movsd	%rcx, %xmm0	# smalldens
	movsd	%r8, %xmm1	# smallpres -- Wait, r8 was used as v counter!
	# I need to restore r8 or use a different register for smallpres.
	# In the function prologue, I pushed r8.
	# But I used r8 as the v counter in the inner loop.
	# So I need to reload smallpres from the stack or use another method.
	# [rbp+16] is qp. [rbp+8] is r9 (pushed). [rbp+0] is rbp (pushed).
	# Let's look at the stack layout:
	# push rbp
	# push rbx
	# push r12
	# push r13
	# push r14
	# push r15
	# push r8
	# push r9
	# sub 16
	# So:
	# [rbp] = old rbp
	# [rbp+8] = rbx
	# [rbp+16] = r12
	# [rbp+24] = r13
	# [rbp+32] = r14
	# [rbp+40] = r15
	# [rbp+48] = r8 (original smallpres)
	# [rbp+56] = r9 (original qm)
	# [rbp+64] = qp (saved earlier)
	
	movsd	[rbp+48], %xmm1	# smallpres
	movq	$0, %r10

.Lfloor_loop:
	cmpq	%r11, %r10
	jge	.Lfloor_done
	
	# qm base
	leaq	(,%r10,56), %rax
	addq	%r9, %rax		# r9 was original qm, but I pushed it and restored it?
	# No, I used r9 in the main loop. I pushed it, so I should pop it later.
	# But I need it now for the floor loop.
	# Let's pop r9 and r8 now? No, I'm still in the function.
	# I saved r9 to [rbp+56].
	movq	[rbp+56], %r12	# r12 = qm
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r12, %rax		# rax = qm + 56*i
	
	# Check density (offset 0)
	movsd	(%rax), %xmm2
	comisd	%xmm0, %xmm2
	jge	.Lno_fd_qm
	movsd	%xmm0, (%rax)
.Lno_fd_qm:
	
	# Check pressure (offset 32)
	leaq	32(%rax), %rax
	movsd	(%rax), %xmm2
	comisd	%xmm1, %xmm2
	jge	.Lno_fp_qm
	movsd	%xmm1, (%rax)
.Lno_fp_qm:
	
	# qp base
	movq	%rbx, %r13
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r13, %rax		# rax = qp + 56*i
	
	# Check density (offset 0)
	movsd	(%rax), %xmm2
	comisd	%xmm0, %xmm2
	jge	.Lno_fd_qp
	movsd	%xmm0, (%rax)
.Lno_fd_qp:
	
	# Check pressure (offset 32)
	leaq	32(%rax), %rax
	movsd	(%rax), %xmm2
	comisd	%xmm1, %xmm2
	jge	.Lno_fp_qp
	movsd	%xmm1, (%rax)
.Lno_fp_qp:
	
	incq	%r10
	jmp	.Lfloor_loop

.Lfloor_done:
	# Epilogue
	addq	$16, %rsp
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_weno, .-spark_weno
	.section .rodata
	.align 8
	.Lc0:		.double 0.0
	.Lc01:		.double 0.1
	.Lc025:	.double 0.25
	.Lc03:		.double 0.3
	.Lc06:		.double 0.6
	.Lc1:		.double 1.0
	.Lc2:		.double 2.0
	.Lc3:		.double 3.0
	.Lc4:		.double 4.0
	.Lc5:		.double 5.0
	.Lc7:		.double 7.0
	.Lc11:		.double 11.0
	.Lc1312:	.double 10.833333333333334
	.Lcinv6:	.double 0.1666666666666667
	.Lceps:		.double 1.0e-36
	.ident "GCC: (Ubuntu) 11.4.0"
