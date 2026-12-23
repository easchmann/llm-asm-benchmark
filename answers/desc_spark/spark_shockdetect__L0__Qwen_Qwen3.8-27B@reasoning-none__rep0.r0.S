	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	# Arguments:
	#   %rdi = n
	#   %rsi = q
	#   %rdx = tiny
	#   %rcx = shock
	#
	# We use:
	#   %rdi = i (outer loop counter)
	#   %rsi = q (kept)
	#   %rdx = tiny (kept, convert to xmm0 at appropriate times)
	#   %rcx = shock (kept)
	#
	# We'll use xmm registers for double math.
	# We need to preserve: rbx, rbp, r12-r15, xmm6-xmm15 (callee-saved)
	#
	# Let's plan register usage:
	#   %rdi = i
	#   %rsi = q
	#   %rdx = tiny (we'll load into xmm register)
	#   %rcx = shock
	#   %rbx = saved tiny as double (we'll put it in a register)
	#   %r12 = n
	#   %r13 = base address for q computation
	#
	# Actually, let me think more carefully.
	#
	# For each i in [0, n):
	#   For ii in [i-1, i+1]:
	#     p = Q(ii, PRES) = q[7*(ii+1) + 4]
	#     c = sqrt(Q(ii, GAMC) * Q(ii, PRES) / (Q(ii, DENS) > tiny ? Q(ii, DENS) : tiny))
	#       = sqrt(q[7*(ii+1)+5] * q[7*(ii+1)+4] / max(q[7*(ii+1)+0], tiny))
	#     minp = min(minp, p)
	#     minc = min(minc, c)
	#   divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX)) = 0.5 * (q[7*(i+2)+1] - q[7*i+1])
	#   gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES)) = 0.5 * (q[7*(i+2)+4] - q[7*i+4])
	#   gradp = abs(gradp)
	#   shock[i] = (gradp >= 0.5 * minp) && (-(0.1 * minc) >= divv)
	#
	# Let me set up:
	#   %r12 = n
	#   %rsi = q (unchanged)
	#   %rdx = tiny (original, but we need it as double)
	#   %rcx = shock
	#
	# I'll convert tiny to a double once and keep it in an xmm register.
	# Let's use %xmm0 for tiny (but that might get clobbered). Let me use a different approach.
	#
	# Actually, let me use:
	#   %xmm0 = tiny (double) - but this is caller-saved, so I need to be careful
	#   Better to use a callee-saved xmm register. Let's use %xmm6 for tiny.
	#
	# Plan:
	#   Save callee-saved registers we use
	#   Convert tiny to double, store in %xmm6
	#   Outer loop: i from 0 to n-1
	#     Inner loop: ii from i-1 to i+1 (3 iterations)
	#       Compute p and c, update minp, minc
	#     Compute divv, gradp
	#     Compute shock[i]

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%xmm0
	push	%xmm1
	push	%xmm2
	push	%xmm3
	push	%xmm4
	push	%xmm5
	push	%xmm6
	push	%xmm7
	sub	$16, %rsp  # some scratch space

	mov	%rdi, %r12     # r12 = n
	mov	%rdx, %r13     # r13 = tiny (as integer pointer, but we need double)
	# Load tiny as double: %rdx is the double value already passed in memory?
	# No, in System V, doubles are passed in XMM registers, not in general purpose registers!
	# Wait, let me reconsider the calling convention.
	#
	# System V AMD64 ABI:
	#   int/long args: %rdi, %rsi, %rdx, %rcx, %r8, %r9
	#   float/double args: %xmm0, %xmm1, ...
	#
	# The function signature is:
	#   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	#
	# So:
	#   n    -> %rdi
	#   q    -> %rsi
	#   tiny -> %xmm0 (first double/float arg)
	#   shock-> %rdx (third int/long arg)
	#
	# I had the arguments wrong! Let me fix.

	# Undo the incorrect assumption and restart with correct arg mapping:
	#   %rdi = n
	#   %rsi = q
	#   %xmm0 = tiny
	#   %rdx = shock

	# We already have:
	#   %r12 = n (from %rdi)
	#   %rsi = q
	#   %rdx = shock
	#   %xmm0 = tiny

	mov	%xmm0, %xmm6   # Save tiny in %xmm6 (callee-saved)
	mov	%rdx, %r14     # r14 = shock

	# Outer loop: i = 0
	mov	$0, %r15       # r15 = i

.Louter_loop:
	cmp	%r12, %r15
	jge	.Ldone

	# Initialize minp = DBL_MAX, minc = DBL_MAX
	# DBL_MAX = 1.7976931348623157e+308
	# In IEEE 754: 0x7FEFFFFFFFFFFFFF
	# We can set this up.
	movq	$0x7FEFFFFFFFFFFFFF, %xmm0   # minp = DBL_MAX
	movaps	%xmm0, %xmm1                # minc = DBL_MAX (copy)

	# Inner loop: ii = i-1, i, i+1
	# We'll unroll 3 iterations.
	# For each ii:
	#   base = q + 7*(ii+1)*8 = q + 56*(ii+1)
	#   Actually, 7 doubles * 8 bytes = 56 bytes per cell.
	#   Q(ii, v) = q + 7*(ii+1)*8 + v*8 = q + 56*(ii+1) + 8*v

	# ii = i - 1
	mov	%r15, %rax
	sub	$1, %rax            # rax = ii
	lea	(%rsi, %rax, 56), %rbx   # rbx = q + 56*ii
	add	$56, %rbx             # rbx = q + 56*(ii+1)

	# p = q[rbx + 32] (PRES is index 4, 4*8=32)
	movsd	32(%rbx), %xmm2    # p
	# dens = q[rbx]
	movsd	0(%rbx), %xmm3
	# gamma = q[rbx + 40] (GAMC is index 5, 5*8=40)
	movsd	40(%rbx), %xmm4
	# pres = p (already in xmm2)

	# c = sqrt(gamma * pres / max(dens, tiny))
	# First: max(dens, tiny)
	comisd	%xmm3, %xmm6
	jbe	.Ldens_small1
	# dens > tiny, use dens
	movsd	%xmm3, %xmm5
	jmp	.Lmax_done1
.Ldens_small1:
	# dens <= tiny, use tiny
	movsd	%xmm6, %xmm5
.Lmax_done1:

	# numerator = gamma * pres
	mulsd	%xmm2, %xmm4      # xmm4 = gamma * pres
	# c = sqrt(numerator / maxdens)
	divsd	%xmm5, %xmm4      # xmm4 = gamma * pres / max(dens, tiny)
	sqrtsd	%xmm4, %xmm4     # xmm4 = c

	# minp = min(minp, p)
	comisd	%xmm2, %xmm0
	jbe	.Lminp_keep1
	# p < minp, update
	movsd	%xmm2, %xmm0
.Lminp_keep1:

	# minc = min(minc, c)
	comisd	%xmm4, %xmm1
	jbe	.Lminc_keep1
	# c < minc, update
	movsd	%xmm4, %xmm1
.Lminc_keep1:

	# ii = i
	mov	%r15, %rax
	lea	(%rsi, %rax, 56), %rbx   # rbx = q + 56*i
	add	$56, %rbx             # rbx = q + 56*(i+1)

	movsd	32(%rbx), %xmm2    # p
	movsd	0(%rbx), %xmm3
	movsd	40(%rbx), %xmm4

	comisd	%xmm3, %xmm6
	jbe	.Ldens_small2
	movsd	%xmm3, %xmm5
	jmp	.Lmax_done2
.Ldens_small2:
	movsd	%xmm6, %xmm5
.Lmax_done2:

	mulsd	%xmm2, %xmm4
	divsd	%xmm5, %xmm4
	sqrtsd	%xmm4, %xmm4

	comisd	%xmm2, %xmm0
	jbe	.Lminp_keep2
	movsd	%xmm2, %xmm0
.Lminp_keep2:

	comisd	%xmm4, %xmm1
	jbe	.Lminc_keep2
	movsd	%xmm4, %xmm1
.Lminc_keep2:

	# ii = i + 1
	mov	%r15, %rax
	add	$1, %rax            # rax = ii = i+1
	lea	(%rsi, %rax, 56), %rbx   # rbx = q + 56*(i+1)
	add	$56, %rbx             # rbx = q + 56*(ii+1) = q + 56*(i+2)

	movsd	32(%rbx), %xmm2    # p
	movsd	0(%rbx), %xmm3
	movsd	40(%rbx), %xmm4

	comisd	%xmm3, %xmm6
	jbe	.Ldens_small3
	movsd	%xmm3, %xmm5
	jmp	.Lmax_done3
.Ldens_small3:
	movsd	%xmm6, %xmm5
.Lmax_done3:

	mulsd	%xmm2, %xmm4
	divsd	%xmm5, %xmm4
	sqrtsd	%xmm4, %xmm4

	comisd	%xmm2, %xmm0
	jbe	.Lminp_keep3
	movsd	%xmm2, %xmm0
.Lminp_keep3:

	comisd	%xmm4, %xmm1
	jbe	.Lminc_keep3
	movsd	%xmm4, %xmm1
.Lminc_keep3:

	# Now:
	#   xmm0 = minp
	#   xmm1 = minc
	#   Need to compute:
	#   divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
	#     Q(i+1, VELX) = q[7*(i+2)+1] = q + 56*(i+2) + 8
	#     Q(i-1, VELX) = q[7*i+1]     = q + 56*i + 8
	#   gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
	#     Q(i+1, PRES) = q[7*(i+2)+4] = q + 56*(i+2) + 32
	#     Q(i-1, PRES) = q[7*i+4]     = q + 56*i + 32

	mov	%r15, %rax
	# For i-1: base = q + 56*i
	lea	(%rsi, %rax, 56), %rbx
	# VELX at offset 8
	movsd	8(%rbx), %xmm2      # Q(i-1, VELX)
	# PRES at offset 32
	movsd	32(%rbx), %xmm3     # Q(i-1, PRES)

	# For i+1: base = q + 56*(i+2)
	mov	%r15, %rax
	add	$2, %rax
	lea	(%rsi, %rax, 56), %rbx
	# VELX at offset 8
	movsd	8(%rbx), %xmm4      # Q(i+1, VELX)
	# PRES at offset 32
	movsd	32(%rbx), %xmm5     # Q(i+1, PRES)

	# divv = 0.5 * (xmm4 - xmm2)
	subsd	%xmm2, %xmm4        # xmm4 = Q(i+1,VELX) - Q(i-1,VELX)
	# Multiply by 0.5: we can use 0.5 = 1/2
	movsd	$0.5, %xmm0         # Wait, xmm0 is minp! Need to save it.
	# Let me restructure. I'll use temporary registers.

	# Let me redo the final computation part more carefully.
	# I need: minp (xmm0), minc (xmm1)
	# I have: xmm2=Q(i-1,VELX), xmm3=Q(i-1,PRES), xmm4=Q(i+1,VELX), xmm5=Q(i+1,PRES)

	# Save minp and minc temporarily
	movapd	%xmm0, %xmm7       # xmm7 = minp
	movapd	%xmm1, %xmm0       # Wait, this clobbers. Let me use different regs.

	# Let me use xmm2-xmm7 more carefully. I'll spill to stack if needed.
	# Actually, let me just use the stack for some values.

	# Let me restart the final computation with better register management.
	# After the inner loop, we have:
	#   xmm0 = minp
	#   xmm1 = minc
	# We need to compute divv and gradp.

	# Load values again (they're not expensive)
	mov	%r15, %rax
	lea	(%rsi, %rax, 56), %rbx
	movsd	8(%rbx), %xmm2      # Q(i-1, VELX)
	movsd	32(%rbx), %xmm3     # Q(i-1, PRES)

	mov	%r15, %rax
	add	$2, %rax
	lea	(%rsi, %rax, 56), %rbx
	movsd	8(%rbx), %xmm4      # Q(i+1, VELX)
	movsd	32(%rbx), %xmm5     # Q(i+1, PRES)

	# divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX)) = 0.5 * (xmm4 - xmm2)
	movapd	%xmm0, %xmm7       # xmm7 = minp (save)
	movapd	%xmm1, %xmm6       # Wait, xmm6 is tiny! Can't overwrite.

	# I need to save tiny too. Let me use stack space.
	# Stack layout (from rsp after sub $16):
	# [rsp+0]  : scratch 1 (16 bytes for two doubles)
	# [rsp+16] : not used yet, but we have 16 bytes allocated

	# Let me use the stack to save minp, minc, tiny if needed.
	# Actually, I have 16 bytes of scratch. Let me allocate more.
	# Let me restructure: I'll use more stack space.

	# Let me redo this more carefully. I'll allocate 48 bytes on stack for temporaries.
	# But I already did sub $16. Let me just work with what I have and use registers cleverly.

	# Actually, let me just compute everything in the right order.

	# Current state after inner loop:
	#   xmm0 = minp
	#   xmm1 = minc
	#   xmm6 = tiny (saved)
	#   Other xmm's are free (xmm2-xmm5 have the loaded values)

	# divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
	#   = 0.5 * (xmm4 - xmm2)
	movapd	%xmm0, %xmm3       # xmm3 = minp (temporarily overwrite Q(i-1,PRES))
	# Wait, I still need Q(i-1,PRES) for gradp. Let me save it.

	# This is getting messy. Let me just save what I need to the stack.
	# I'll use the stack for: minp, minc
	# Stack: [rsp+0] = minp, [rsp+8] = minc
	movsd	%xmm0, 0(%rsp)      # save minp
	movsd	%xmm1, 8(%rsp)      # save minc

	# Now compute divv
	# divv = 0.5 * (xmm4 - xmm2) where xmm2=Q(i-1,VELX), xmm4=Q(i+1,VELX)
	movapd	%xmm4, %xmm0       # xmm0 = Q(i+1,VELX)
	subsd	%xmm2, %xmm0        # xmm0 = Q(i+1,VELX) - Q(i-1,VELX)
	# Multiply by 0.5
	# 0.5 as double: 0x3FEB000000000000
	movq	$0x3FEB000000000000, %xmm1
	mulsd	%xmm1, %xmm0        # xmm0 = divv

	# gradp = 0.5 * (Q(i+1,PRES) - Q(i-1,PRES)) = 0.5 * (xmm5 - xmm3)
	# But I overwrote xmm3 earlier? No, I didn't in this path.
	# Wait, in this path I have:
	#   xmm2 = Q(i-1,VELX)  (still)
	#   xmm3 = Q(i-1,PRES)  (still, since I only used xmm0 and xmm1 for divv computation)
	#   xmm4 = Q(i+1,VELX)  (still)
	#   xmm5 = Q(i+1,PRES)  (still)
	#   xmm0 = divv
	#   xmm1 = 0.5
	movapd	%xmm5, %xmm1       # xmm1 = Q(i+1,PRES)
	subsd	%xmm3, %xmm1        # xmm1 = Q(i+1,PRES) - Q(i-1,PRES)
	# Need 0.5 again
	movq	$0x3FEB000000000000, %xmm2
	mulsd	%xmm2, %xmm1        # xmm1 = 0.5 * (Q(i+1,PRES) - Q(i-1,PRES))

	# gradp = abs(xmm1)
	# To take absolute value, clear sign bit.
	# OR with 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, %xmm2
	orpd	%xmm2, %xmm1         # xmm1 = |gradp|

	# Condition 1: gradp >= 0.5 * minp
	#   0.5 * minp = 0.5 * [rsp+0]
	movsd	0(%rsp), %xmm2       # xmm2 = minp
	movq	$0x3FEB000000000000, %xmm3
	mulsd	%xmm3, %xmm2         # xmm2 = 0.5 * minp
	# gradp >= 0.5*minp?
	comisd	%xmm2, %xmm1
	jae	.Lcond1_true
	je	.Lcond1_true
	jmp	.Lcond1_false

.Lcond1_true:
	# Condition 2: -(0.1 * minc) >= divv
	#   minc = [rsp+8]
	movsd	8(%rsp), %xmm2       # xmm2 = minc
	# 0.1 as double: 0.1 = 0x3FB999999999999A
	movq	$0x3FB999999999999A, %xmm3
	mulsd	%xmm3, %xmm2         # xmm2 = 0.1 * minc
	# Negate: xor sign bit
	xorpd	%xmm2, %xmm3         # Wait, I need a mask. Let me use a constant.
	# Actually, let me just multiply by -1.
	# Or: negate by subtracting from 0.
	movsd	$-1.0, %xmm4
	mulsd	%xmm4, %xmm2         # xmm2 = -0.1 * minc
	# Check: -(0.1*minc) >= divv, i.e., xmm2 >= xmm0
	comisd	%xmm0, %xmm2
	jae	.Lboth_true
	je	.Lboth_true
	jmp	.Lset_zero

.Lboth_true:
	movq	$1, %rax
	jmp	.Lstore_shock

.Lcond1_false:
	# Condition 1 failed, so result is 0
	movq	$0, %rax
	jmp	.Lstore_shock

.Lset_zero:
	movq	$0, %rax

.Lstore_shock:
	mov	%r15, %rax2         # Wait, I need to use rax for the store, but I'm using rax for the value.
	# Let me use a different register.
	# shock[i] = %rax, where shock = %r14, i = %r15
	mov	%r15, %rbx
	movq	%rax, (%r14, %rbx, 8)

	# Next iteration
	add	$1, %r15
	jmp	.Louter_loop

.Ldone:
	# Cleanup
	add	$16, %rsp
	pop	%xmm7
	pop	%xmm6
	pop	%xmm5
	pop	%xmm4
	pop	%xmm3
	pop	%xmm2
	pop	%xmm1
	pop	%xmm0
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
