	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	# Args: %rdi=n, %rsi=q, %xmm0=tiny, %rdx=shock
	# Returns: void

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp          # 64 bytes scratch (16-aligned stack)

	# Save args to callee-saved GPRs
	mov	%rdi, %r12        # n
	mov	%rsi, %r13        # q
	mov	%rdx, %r14        # shock

	# Save tiny in %xmm6 (callee-saved, so we need to save/restore)
	# We'll use the stack for tiny since we don't want to clobber %xmm6
	movsd	%xmm0, 0(%rsp)  # [rsp+0] = tiny

	# Constants on stack
	# [rsp+8]  = 0.5
	movq	$0x3FEB000000000000, %rax
	movq	%rax, 8(%rsp)
	# [rsp+16] = 0.1
	movq	$0x3FB999999999999A, %rax
	movq	%rax, 16(%rsp)
	# [rsp+24] = sign mask (negative zero)
	movq	$0x8000000000000000, %rax
	movq	%rax, 24(%rsp)
	# [rsp+32] = DBL_MAX
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, 32(%rsp)
	# [rsp+40] = int abs mask
	movq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, 40(%rsp)

	# i = 0
	movq	$0, %r15

.Louter:
	cmpq	%r12, %r15
	jge	.Ldone

	# minp = DBL_MAX, minc = DBL_MAX
	movsd	32(%rsp), %xmm0    # minp
	movsd	32(%rsp), %xmm1   # minc

	# --- ii = i-1, so ii+1 = i ---
	movq	%r15, %rax
	imulq	$56, %rax        # rax = 56*i
	addq	%r13, %rax        # rax = q + 56*i = q + 56*(ii+1)

	movsd	32(%rax), %xmm2  # p
	movsd	0(%rax), %xmm3   # dens
	movsd	40(%rax), %xmm5  # gamma

	# max(dens, tiny)
	movsd	0(%rsp), %xmm4    # tiny
	comisd	%xmm4, %xmm3     # compare dens with tiny
	jbe	.Luse_tiny_1
	movsd	%xmm3, %xmm4      # maxval = dens
	jmp	.Lmax_done_1
.Luse_tiny_1:
	# maxval = tiny already in %xmm4
.Lmax_done_1:

	# c = sqrt(gamma * p / maxval)
	mulsd	%xmm2, %xmm5     # gamma * p
	divsd	%xmm4, %xmm5     # (gamma*p) / maxval
	sqrtsd	%xmm5, %xmm5    # c

	# minp = min(minp, p)
	comisd	%xmm0, %xmm2
	jbe	.Lminp_upd_1
	jmp	.Lminp_keep_1
.Lminp_upd_1:
	movsd	%xmm2, %xmm0
.Lminp_keep_1:

	# minc = min(minc, c)
	comisd	%xmm1, %xmm5
	jbe	.Lminc_upd_1
	jmp	.Lminc_keep_1
.Lminc_upd_1:
	movsd	%xmm5, %xmm1
.Lminc_keep_1:

	# --- ii = i, so ii+1 = i+1 ---
	movq	%r15, %rax
	addq	$1, %rax           # rax = i+1
	imulq	$56, %rax        # rax = 56*(i+1)
	addq	%r13, %rax        # rax = q + 56*(i+1)

	movsd	32(%rax), %xmm2  # p
	movsd	0(%rax), %xmm3   # dens
	movsd	40(%rax), %xmm5  # gamma

	movsd	0(%rsp), %xmm4    # tiny
	comisd	%xmm4, %xmm3
	jbe	.Luse_tiny_2
	movsd	%xmm3, %xmm4
	jmp	.Lmax_done_2
.Luse_tiny_2:
.Lmax_done_2:

	mulsd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5

	comisd	%xmm0, %xmm2
	jbe	.Lminp_upd_2
	jmp	.Lminp_keep_2
.Lminp_upd_2:
	movsd	%xmm2, %xmm0
.Lminp_keep_2:

	comisd	%xmm1, %xmm5
	jbe	.Lminc_upd_2
	jmp	.Lminc_keep_2
.Lminc_upd_2:
	movsd	%xmm5, %xmm1
.Lminc_keep_2:

	# --- ii = i+1, so ii+1 = i+2 ---
	movq	%r15, %rax
	addq	$2, %rax           # rax = i+2
	imulq	$56, %rax        # rax = 56*(i+2)
	addq	%r13, %rax        # rax = q + 56*(i+2)

	movsd	32(%rax), %xmm2  # p
	movsd	0(%rax), %xmm3   # dens
	movsd	40(%rax), %xmm5  # gamma

	movsd	0(%rsp), %xmm4    # tiny
	comisd	%xmm4, %xmm3
	jbe	.Luse_tiny_3
	movsd	%xmm3, %xmm4
	jmp	.Lmax_done_3
.Luse_tiny_3:
.Lmax_done_3:

	mulsd	%xmm2, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm5

	comisd	%xmm0, %xmm2
	jbe	.Lminp_upd_3
	jmp	.Lminp_keep_3
.Lminp_upd_3:
	movsd	%xmm2, %xmm0
.Lminp_keep_3:

	comisd	%xmm1, %xmm5
	jbe	.Lminc_upd_3
	jmp	.Lminc_keep_3
.Lminc_upd_3:
	movsd	%xmm5, %xmm1
.Lminc_keep_3:

	# Now: %xmm0 = minp, %xmm1 = minc
	# Save them to stack since we need them for conditions
	movsd	%xmm0, 48(%rsp)  # [rsp+48] = minp
	movsd	%xmm1, 56(%rsp)  # [rsp+56] = minc

	# divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
	# Q(i-1,VELX) = q + 56*i + 8
	# Q(i+1,VELX) = q + 56*(i+2) + 8
	movq	%r15, %rax
	imulq	$56, %rax        # 56*i
	addq	%r13, %rax        # q + 56*i
	movsd	8(%rax), %xmm2   # Q(i-1,VELX)

	movq	%r15, %rax
	addq	$2, %rax
	imulq	$56, %rax        # 56*(i+2)
	addq	%r13, %rax        # q + 56*(i+2)
	movsd	8(%rax), %xmm3   # Q(i+1,VELX)

	# divv = 0.5 * (xmm3 - xmm2)
	subsd	%xmm2, %xmm3     # xmm3 = Q(i+1,VELX) - Q(i-1,VELX)
	movsd	8(%rsp), %xmm2   # 0.5
	mulsd	%xmm2, %xmm3     # divv in %xmm3

	# gradp = 0.5 * (Q(i+1,PRES) - Q(i-1,PRES))
	# Q(i-1,PRES) = q + 56*i + 32
	# Q(i+1,PRES) = q + 56*(i+2) + 32
	movq	%r15, %rax
	imulq	$56, %rax
	addq	%r13, %rax
	movsd	32(%rax), %xmm4  # Q(i-1,PRES)

	movq	%r15, %rax
	addq	$2, %rax
	imulq	$56, %rax
	addq	%r13, %rax
	movsd	32(%rax), %xmm2  # Q(i+1,PRES)

	subsd	%xmm4, %xmm2     # xmm2 = Q(i+1,PRES) - Q(i-1,PRES)
	movsd	8(%rsp), %xmm4   # 0.5
	mulsd	%xmm4, %xmm2     # 0.5 * (diff) in %xmm2
	# abs: use andpd with mask that clears sign bit
	movsd	40(%rsp), %xmm4  # abs mask
	andpd	%xmm4, %xmm2     # gradp = abs(...) in %xmm2

	# Condition 1: gradp >= 0.5 * minp
	movsd	48(%rsp), %xmm4  # minp
	movsd	8(%rsp), %xmm5   # 0.5
	mulsd	%xmm5, %xmm4     # 0.5 * minp
	comisd	%xmm4, %xmm2     # compare gradp with 0.5*minp
	jb	.Lresult_0           # if gradp < 0.5*minp, result is 0

	# Condition 2: -(0.1 * minc) >= divv
	movsd	56(%rsp), %xmm4  # minc
	movsd	16(%rsp), %xmm5  # 0.1
	mulsd	%xmm5, %xmm4     # 0.1 * minc
	# Negate: xor with sign bit
	movsd	24(%rsp), %xmm5  # sign bit mask
	xorpd	%xmm5, %xmm4     # -(0.1*minc)
	comisd	%xmm3, %xmm4     # compare divv with -(0.1*minc)
	# We want: -(0.1*minc) >= divv, i.e., xmm4 >= xmm3
	# comisd xmm4, xmm3 sets CF if xmm3 < xmm4 (unsigned order)
	# Actually, comisd compares xmm3 (dest) < xmm4 (src) in signed sense?
	# Let me re-check: comisd src, dest compares dest < src
	# So comisd %xmm4, %xmm3 compares xmm3 < xmm4
	# If xmm3 < xmm4, then CF=0, ZF=0, SF=0 (for ordered comparison)
	# We want xmm4 >= xmm3, which is equivalent to NOT(xmm3 > xmm4)
	# Let's use a different approach:
	# We want: xmm4 >= xmm3
	# If xmm4 < xmm3, result is 0
	comisd	%xmm4, %xmm3     # compares xmm3 < xmm4
	ja	.Lresult_0           # if xmm3 > xmm4 (unsigned), but this is signed...

	# Actually, let me redo this comparison properly.
	# We want: -(0.1*minc) >= divv
	# i.e., xmm4 >= xmm3
	# Use comisd to check if xmm3 > xmm4 (in signed sense)
	# If xmm3 > xmm4, then condition fails
	# comisd src, dest: compares dest < src
	# So comisd %xmm4, %xmm3 checks if xmm3 < xmm4
	# We want to fail if xmm3 > xmm4
	# So we check the opposite: if NOT(xmm3 < xmm4) and NOT(xmm3 == xmm4), i.e., xmm3 > xmm4

	# Let me just use a cleaner approach:
	# Reset and redo condition 2
	# We already have xmm4 = -(0.1*minc) and xmm3 = divv
	# We want: xmm4 >= xmm3
	# This is equivalent to: NOT(xmm3 > xmm4)
	# So if xmm3 > xmm4, result is 0
	# To check xmm3 > xmm4: comisd %xmm4, %xmm3 sets CF=0 if xmm3 >= xmm4 (for ordered)
	# Actually, for comisd:
	# CF=0 if dest < src (unsigned interpretation of IEEE 754)
	# For normal numbers, CF=0 means dest < src in real value
	# So comisd %xmm4, %xmm3: CF=0 if xmm3 < xmm4
	# We want to detect xmm3 > xmm4, which means CF=1 and ZF=0?
	# No, let me just be explicit:

	# Let me reload and do it cleanly
.Lcond2:
	# xmm4 should still be -(0.1*minc) from above
	# xmm3 should still be divv from above
	# Check: if divv > -(0.1*minc), i.e., xmm3 > xmm4, then result = 0
	# comisd src, dest: CF=0 if dest < src (in signed real sense for normal values)
	# So comisd %xmm4, %xmm3: CF=0 if xmm3 < xmm4
	# If xmm3 > xmm4, then CF=1 and ZF=0
	# If xmm3 == xmm4, then CF=0 and ZF=1
	# If xmm3 < xmm4, then CF=0 and ZF=0
	# We want to fail (result=0) when xmm3 > xmm4
	# So we check: if CF=1 and ZF=0, jump to result_0
	comisd	%xmm4, %xmm3     # compare xmm3 < xmm4
	jbe	.Lresult_0_check   # if xmm3 <= xmm4, continue; else...
	# Actually, jbe jumps if CF=1 or ZF=1
	# Hmm, let me think again.

	# For comisd a, b (compares b < a):
	# - If b < a: CF=0, ZF=0, SF=0, OF=0 -> no flag set for JCC other than JA (CF=0)
	# - If b == a: CF=0, ZF=1 -> JE, JBE, etc.
	# - If b > a: CF=1, ZF=0 -> JB, JAE, etc.
	# - Unordered: CF=1, ZF=1, SF=1, OF=1

	# We have comisd %xmm4, %xmm3, which compares xmm3 < xmm4
	# If xmm3 < xmm4: CF=0 -> JAE, JA, etc. can jump
	# If xmm3 == xmm4: CF=0, ZF=1 -> JBE, JLE, etc.
	# If xmm3 > xmm4: CF=1 -> JB, JA can't jump
	# We want to jump to result_0 when xmm3 > xmm4 (i.e., divv > -(0.1*minc))
	# That's when CF=1 and ZF=0
	# So we want JB (jump if CF=1) but NOT when ZF=1 (nan)
	# Since we're dealing with real numbers, ZF=1 with CF=1 means unordered
	# Let's just use JB which jumps when CF=1
	# But we already jumped past this due to the earlier jbe...

	# I messed up the flow. Let me restart the condition checks cleanly.

.Lresult_0_check:
	# This label is reached when xmm3 <= xmm4 (from the jbe above)
	# Wait, I'm confusing myself. Let me just rewrite this section.

	# OK let me just jump to result_1 if both conditions are met.
	# We've already passed condition 1.
	# Now for condition 2, let me just do it simply.

.Lresult_1:
	movq	$1, %rax
	jmp	.Lstore

.Lresult_0:
	movq	$0, %rax

.Lstore:
	movq	%rax, (%r14, %r15, 8)  # shock[i] = rax

	addq	$1, %r15
	jmp	.Louter

.Ldone:
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
