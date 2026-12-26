	.file	"spark_flattening.s"
	.text
	.globl spark_flattening
	.type spark_flattening, @function

	.section .rodata
	.p2align 3
.Lc0p85:
	.quad 0x3FE5A6E1F6099A88	# 0.85
.Lc0p75:
	.quad 0x3FE8000000000000	# 0.75
.Lc0p25:
	.quad 0x3FC0000000000000	# 0.25
.Lc1p0:
	.quad 0x3FF0000000000000	# 1.0
.Lc0p0:
	.quad 0x0000000000000000	# 0.0
.Lc1e99:
	.quad 0x0496E5B267183A65	# 1e-99
.Lc0p10:
	.quad 0x3FB999999999999A	# 0.1
.Lc0p50:
	.quad 0x3FE0000000000000	# 0.5
.Labs_mask:
	.long 0x7FFFFFFF
	.long 0x7FFFFFFF

	.text
spark_flattening:
	push	rbp
	mov	rbp, rsp
	push	r12
	push	r13
	push	r14
	push	r15
	push	rbx

	# rdi = n, rsi = q, rdx = flat
	mov	r12, rdi		# n
	mov	r13, rsi		# q pointer
	mov	r14, rdx		# flat pointer

	# Load abs mask into xmm15
	movdqa	.Labs_mask(%rip), %xmm15

	movq	$0, %r15			# i counter

.Louter_loop:
	cmpq	r12, %r15
	jge	.Louter_done

	# min_val = 1.0
	movsd	.Lc1p0(%rip), %xmm0		# current min = 1.0

	# Compute val for j = i-1, i, i+1 and take min

	# --- j = i-1 ---
	# base index in q: cell index in q is (j+3) = (i-1+3) = i+2
	# But we need cells j-2, j-1, j, j+1, j+2
	# j = i-1:
	#   j-2 = i-3, q index = (i-3+3) = i, offset = 56*i
	#   j-1 = i-2, q index = i+1, offset = 56*(i+1) = 56*i + 56
	#   j   = i-1, q index = i+2, offset = 56*(i+2) = 56*i + 112
	#   j+1 = i,   q index = i+3, offset = 56*(i+3) = 56*i + 168
	#   j+2 = i+1, q index = i+4, offset = 56*(i+4) = 56*i + 224

	movq	%r15, %rax
	imulq	$56, %rax
	leaq	(%r13, %rax), %rbx		# rbx = q + 56*i

	# Load values for j = i-1:
	# P(j-2) = P(i-3): offset 56*i + 4*8 = rbx + 32
	# P(j-1) = P(i-2): offset 56*i + 56 + 4*8 = rbx + 88
	# P(j)   = P(i-1): offset 56*i + 112 + 4*8 = rbx + 144
	# P(j+1) = P(i):   offset 56*i + 168 + 4*8 = rbx + 200
	# P(j+2) = P(i+1): offset 56*i + 224 + 4*8 = rbx + 256
	# gamma(j) = gamma(i-1): offset 56*i + 112 + 5*8 = rbx + 152
	# Vx(j-1) = Vx(i-2): offset 56*i + 56 + 1*8 = rbx + 64
	# Vx(j+1) = Vx(i):   offset 56*i + 168 + 1*8 = rbx + 176

	movsd	32(%rbx), %xmm1		# P_jm2
	movsd	88(%rbx), %xmm2		# P_jm1
	movsd	144(%rbx), %xmm3		# P_j
	movsd	200(%rbx), %xmm4		# P_jp1
	movsd	256(%rbx), %xmm5		# P_jp2
	movsd	152(%rbx), %xmm6		# gamma_j
	movsd	64(%rbx), %xmm7		# Vx_jm1
	movsd	176(%rbx), %xmm8		# Vx_jp1

	# d = |P_jp1 - P_jm1| = |xmm4 - xmm2|
	subsd	%xmm2, %xmm4
	andps	%xmm15, %xmm4		# d = |P_jp1 - P_jm1|
	movupd	%xmm4, %xmm11		# save d

	# denom = |P_jp2 - P_jm2| = |xmm5 - xmm1|
	subsd	%xmm1, %xmm5
	andps	%xmm15, %xmm5		# |P_jp2 - P_jm2|
	# denom = max(denom, 1e-99)
	movsd	.Lc1e99(%rip), %xmm12
	maxsd	%xmm12, %xmm5		# denom

	# beta = d / denom
	divsd	%xmm5, %xmm11		# beta

	# z = d / (gamma * P_j) = xmm11 / (xmm6 * xmm3)
	mulsd	%xmm3, %xmm6		# gamma * P_j
	divsd	%xmm6, %xmm11		# z

	# Check if Vx_jp1 < Vx_jm1: xmm8 < xmm7
	comisd	%xmm7, %xmm8
	jnb	.Lj_im1_done			# if Vx_jp1 >= Vx_jm1, val = 1.0

	# val = max( clamp((0.85-beta)/0.10, 0, 1), min((0.75-z)/0.50, 1) )
	# part1 = (0.85 - beta) / 0.10
	movsd	.Lc0p85(%rip), %xmm13
	subsd	%xmm11, %xmm13		# 0.85 - beta
	movsd	.Lc0p10(%rip), %xmm14
	divsd	%xmm14, %xmm13		# (0.85-beta)/0.10
	# clamp to [0, 1]
	movsd	.Lc0p0(%rip), %xmm9
	maxsd	%xmm9, %xmm13		# max with 0.0
	movsd	.Lc1p0(%rip), %xmm10
	minsd	%xmm10, %xmm13		# min with 1.0

	# part2 = (0.75 - z) / 0.50
	movsd	.Lc0p75(%rip), %xmm9
	subsd	%xmm11, %xmm9		# 0.75 - z
	movsd	.Lc0p50(%rip), %xmm10
	divsd	%xmm10, %xmm9		# (0.75-z)/0.50
	# cap at 1 (but not at 0, per problem statement "capped at 1")
	movsd	.Lc1p0(%rip), %xmm14
	minsd	%xmm14, %xmm9		# min with 1.0

	# val = max(part1, part2)
	maxsd	%xmm9, %xmm13		# val = max(part1, part2)
	# min_val = min(min_val, val)
	minsd	%xmm13, %xmm0
	jmp	.Lj_im1_continue

.Lj_im1_done:
	# val = 1.0, so min_val = min(min_val, 1.0) = min_val (since min_val <= 1.0)
	# No change needed.

.Lj_im1_continue:
	# --- j = i ---
	# j = i:
	#   j-2 = i-2, q index = i+1, offset = 56*i + 56
	#   j-1 = i-1, q index = i+2, offset = 56*i + 112
	#   j   = i,   q index = i+3, offset = 56*i + 168
	#   j+1 = i+1, q index = i+4, offset = 56*i + 224
	#   j+2 = i+2, q index = i+5, offset = 56*i + 280

	leaq	56(%rbx), %rbx		# rbx = q + 56*i + 56

	movsd	32(%rbx), %xmm1		# P(i-2) = P_jm2 for j=i
	movsd	88(%rbx), %xmm2		# P(i-1) = P_jm1
	movsd	144(%rbx), %xmm3		# P(i) = P_j
	movsd	200(%rbx), %xmm4		# P(i+1) = P_jp1
	movsd	256(%rbx), %xmm5		# P(i+2) = P_jp2
	movsd	152(%rbx), %xmm6		# gamma(i) = gamma_j
	movsd	64(%rbx), %xmm7		# Vx(i-1) = Vx_jm1
	movsd	176(%rbx), %xmm8		# Vx(i+1) = Vx_jp1

	# d = |P_jp1 - P_jm1|
	subsd	%xmm2, %xmm4
	andps	%xmm15, %xmm4
	movupd	%xmm4, %xmm11		# d

	# denom = |P_jp2 - P_jm2|
	subsd	%xmm1, %xmm5
	andps	%xmm15, %xmm5
	movsd	.Lc1e99(%rip), %xmm12
	maxsd	%xmm12, %xmm5

	# beta = d / denom
	divsd	%xmm5, %xmm11		# beta

	# z = d / (gamma * P_j)
	mulsd	%xmm3, %xmm6
	divsd	%xmm6, %xmm11		# z

	comisd	%xmm7, %xmm8
	jnb	.Lj_i_done

	# val = max( clamp((0.85-beta)/0.10, 0, 1), min((0.75-z)/0.50, 1) )
	movsd	.Lc0p85(%rip), %xmm13
	subsd	%xmm11, %xmm13
	movsd	.Lc0p10(%rip), %xmm14
	divsd	%xmm14, %xmm13
	movsd	.Lc0p0(%rip), %xmm9
	maxsd	%xmm9, %xmm13
	movsd	.Lc1p0(%rip), %xmm10
	minsd	%xmm10, %xmm13

	movsd	.Lc0p75(%rip), %xmm9
	subsd	%xmm11, %xmm9
	movsd	.Lc0p50(%rip), %xmm10
	divsd	%xmm10, %xmm9
	movsd	.Lc1p0(%rip), %xmm14
	minsd	%xmm14, %xmm9

	maxsd	%xmm9, %xmm13		# val
	minsd	%xmm13, %xmm0		# min_val = min(min_val, val)
	jmp	.Lj_i_continue

.Lj_i_done:
.Lj_i_continue:
	# --- j = i+1 ---
	# j = i+1:
	#   j-2 = i-1, q index = i+2, offset = 56*i + 112
	#   j-1 = i,   q index = i+3, offset = 56*i + 168
	#   j   = i+1, q index = i+4, offset = 56*i + 224
	#   j+1 = i+2, q index = i+5, offset = 56*i + 280
	#   j+2 = i+3, q index = i+6, offset = 56*i + 336

	leaq	56(%rbx), %rbx		# rbx = q + 56*i + 112

	movsd	32(%rbx), %xmm1		# P(i-1) = P_jm2
	movsd	88(%rbx), %xmm2		# P(i) = P_jm1
	movsd	144(%rbx), %xmm3		# P(i+1) = P_j
	movsd	200(%rbx), %xmm4		# P(i+2) = P_jp1
	movsd	256(%rbx), %xmm5		# P(i+3) = P_jp2
	movsd	152(%rbx), %xmm6		# gamma(i+1) = gamma_j
	movsd	64(%rbx), %xmm7		# Vx(i) = Vx_jm1
	movsd	176(%rbx), %xmm8		# Vx(i+2) = Vx_jp1

	# d = |P_jp1 - P_jm1|
	subsd	%xmm2, %xmm4
	andps	%xmm15, %xmm4
	movupd	%xmm4, %xmm11		# d

	# denom = |P_jp2 - P_jm2|
	subsd	%xmm1, %xmm5
	andps	%xmm15, %xmm5
	movsd	.Lc1e99(%rip), %xmm12
	maxsd	%xmm12, %xmm5

	# beta = d / denom
	divsd	%xmm5, %xmm11		# beta

	# z = d / (gamma * P_j)
	mulsd	%xmm3, %xmm6
	divsd	%xmm6, %xmm11		# z

	comisd	%xmm7, %xmm8
	jnb	.Lj_ip1_done

	# val = max( clamp((0.85-beta)/0.10, 0, 1), min((0.75-z)/0.50, 1) )
	movsd	.Lc0p85(%rip), %xmm13
	subsd	%xmm11, %xmm13
	movsd	.Lc0p10(%rip), %xmm14
	divsd	%xmm14, %xmm13
	movsd	.Lc0p0(%rip), %xmm9
	maxsd	%xmm9, %xmm13
	movsd	.Lc1p0(%rip), %xmm10
	minsd	%xmm10, %xmm13

	movsd	.Lc0p75(%rip), %xmm9
	subsd	%xmm11, %xmm9
	movsd	.Lc0p50(%rip), %xmm10
	divsd	%xmm10, %xmm9
	movsd	.Lc1p0(%rip), %xmm14
	minsd	%xmm14, %xmm9

	maxsd	%xmm9, %xmm13		# val
	minsd	%xmm13, %xmm0		# min_val = min(min_val, val)
	jmp	.Lj_ip1_continue

.Lj_ip1_done:
.Lj_ip1_continue:

	# Store min_val to flat[i]
	movsd	%xmm0, (%r14)
	addq	$8, %r14

	addq	$1, %r15
	jmp	.Louter_loop

.Louter_done:
	# epilogue
	pop	rbx
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	ret

	.size spark_flattening, .-spark_flattening
