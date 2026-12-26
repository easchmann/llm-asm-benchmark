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
	sub	$32, %rsp          # 32 bytes scratch

	# Save args to callee-saved GPRs
	mov	%rdi, %r12        # n
	mov	%rsi, %r13        # q
	mov	%rdx, %r14        # shock

	# Save tiny in %xmm6 (callee-saved, so we need to save/restore)
	movsd	%xmm0, %xmm6    # %xmm6 = tiny

	# i = 0
	movq	$0, %r15

.Louter:
	cmpq	%r12, %r15
	jge	.Ldone

	# minp = DBL_MAX, minc = DBL_MAX
	# DBL_MAX = 0x7FEFFFFFFFFFFFFF
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movsd	%xmm0, %xmm0     # clear (not needed, just for clarity)
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, (%rsp)      # store DBL_MAX to stack as minp
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, 8(%rsp)     # store DBL_MAX to stack as minc

	movsd	(%rsp), %xmm0    # minp
	movsd	8(%rsp), %xmm1   # minc

	# Inner loop: 3 iterations for ii = i-1, i, i+1
	# For each ii:
	#   base = q + 56*(ii+1)
	#   p = base + 32
	#   dens = base + 0
	#   gamma = base + 40
	#   c = sqrt(gamma * p / max(dens, tiny))
	#   minp = min(minp, p)
	#   minc = min(minc, c)

	# --- ii = i-1, so ii+1 = i ---
	movq	%r15, %rax
	imulq	$56, %rax        # rax = 56*i
	addq	%r13, %rax        # rax = q + 56*i = q + 56*(ii+1)

	movsd	32(%rax), %xmm2  # p
	movsd	0(%rax), %xmm3   # dens
	movsd	40(%rax), %xmm5  # gamma

	# max(dens, tiny)
	comisd	%xmm6, %xmm3    # compare dens, tiny; sets flags if dens > tiny
	jbe	.Luse_tiny_1
	movsd	%xmm3, %xmm4     # maxval = dens
	jmp	.Lmax_done_1
.Luse_tiny_1:
	movsd	%xmm6, %xmm4     # maxval = tiny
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

	comisd	%xmm6, %xmm3
	jbe	.Luse_tiny_2
	movsd	%xmm3, %xmm4
	jmp	.Lmax_done_2
.Luse_tiny_2:
	movsd	%xmm6, %xmm4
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

	comisd	%xmm6, %xmm3
	jbe	.Luse_tiny_3
	movsd	%xmm3, %xmm4
	jmp	.Lmax_done_3
.Luse_tiny_3:
	movsd	%xmm6, %xmm4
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
	movsd	%xmm0, 0(%rsp)   # [rsp+0] = minp
	movsd	%xmm1, 8(%rsp)   # [rsp+8] = minc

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
	movq	$0x3FEB000000000000, %rax
	movsd	%xmm0, %xmm0     # save
	movq	%rax, (%rsp+16)
	movsd	16(%rsp), %xmm5  # 0.5
	movsd	0(%rsp), %xmm0   # restore minp
	mulsd	%xmm5, %xmm3     # divv in %xmm3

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
	movsd	16(%rsp), %xmm5  # 0.5
	mulsd	%xmm5, %xmm2     # 0.5 * (diff) in %xmm2
	# abs
	movq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, 24(%rsp)
	movsd	24(%rsp), %xmm4
	andpd	%xmm4, %xmm2     # gradp = abs(...) in %xmm2

	# Condition 1: gradp >= 0.5 * minp
	# minp is at [rsp+0]
	movsd	0(%rsp), %xmm4   # minp
	movsd	16(%rsp), %xmm5  # 0.5
	mulsd	%xmm5, %xmm4     # 0.5 * minp
	comisd	%xmm4, %xmm2     # compare gradp with 0.5*minp
	jb	.Lresult_0           # if gradp < 0.5*minp, result is 0

	# Condition 2: -(0.1 * minc) >= divv
	# minc is at [rsp+8]
	movsd	8(%rsp), %xmm4   # minc
	movq	$0x3FB999999999999A, %rax
	movq	%rax, 24(%rsp)
	movsd	24(%rsp), %xmm5  # 0.1
	mulsd	%xmm5, %xmm4     # 0.1 * minc
	movq	$0x8000000000000000, %rax
	movq	%rax, 24(%rsp)
	movsd	24(%rsp), %xmm5  # sign bit mask
	xorpd	%xmm5, %xmm4     # -(0.1*minc)
	comisd	%xmm4, %xmm3     # compare divv with -(0.1*minc)
	# We want: -(0.1*minc) >= divv, i.e., xmm4 >= xmm3
	jb	.Lresult_0           # if xmm4 < xmm3, result is 0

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
	add	$32, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
