	.text
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	# void spark_flattening(long n, const double *q, double *flat)
	# rdi = n, rsi = q, rdx = flat
	pushq %rbp
	movq %rsp, %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx

	movq %rdi, %r15   # r15 = n
	movq %rsi, %r14   # r14 = q
	movq %rdx, %r13   # r13 = flat

	# Constants in memory relative to rbp
	# [rbp-8]  = 1e-99
	# [rbp-16] = 0.85
	# [rbp-24] = 0.75
	# [rbp-32] = 0.25
	# [rbp-40] = 1.0
	# [rbp-48] = 0.0
	# [rbp-56] = 10.0 (1/0.1)
	# [rbp-64] = 2.0  (1/0.5)
	movsd $1e-99, -8(%rbp)
	movsd $0.85, -16(%rbp)
	movsd $0.75, -24(%rbp)
	movsd $0.25, -32(%rbp)
	movsd $1.0, -40(%rbp)
	movsd $0.0, -48(%rbp)
	movsd $10.0, -56(%rbp)
	movsd $2.0, -64(%rbp)

	movq $0, %r12  # r12 = i (loop counter)
	jmp .Lloop_start

.Lloop_start:
	cmpq %r15, %r12
	jge .Ldone

	# m = 1.0
	movsd -40(%rbp), %xmm0  # xmm0 = m = 1.0

	# Loop over j_offset = 0, 1, 2 (corresponding to j = i-1, i, i+1)
	movq $0, %r10   # r10 = j_offset

.Linner_loop:
	# j = i - 1 + j_offset
	movq %r12, %r11
	subq $1, %r11
	addq %r10, %r11   # r11 = j

	# --- Load pressure values ---
	# p[j-1]: cell j-1, field 4, offset = 56*(j+2) + 32
	movq %r11, %rax
	addq $2, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $32, %rax
	addq %r14, %rax
	movsd (%rax), %xmm1    # xmm1 = p[j-1]

	# p[j+1]: cell j+1, field 4, offset = 56*(j+4) + 32
	movq %r11, %rax
	addq $4, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $32, %rax
	addq %r14, %rax
	movsd (%rax), %xmm2    # xmm2 = p[j+1]

	# d1 = |p[j+1] - p[j-1]|
	movsd %xmm2, %xmm3
	subsd %xmm1, %xmm3     # xmm3 = p[j+1] - p[j-1]
	# Take absolute value
	movsd %xmm3, %xmm4
	andpd $0x8000000000000000, %xmm4  # sign mask
	xorpd %xmm4, %xmm3
	# But if it was negative, we need to negate. Let me use a proper abs.
	# Actually, the XOR trick only works if we first check. Let me use:
	# if xmm3 < 0, negate it.
	# The above doesn't work correctly. Let me redo:
	movsd %xmm2, %xmm3
	subsd %xmm1, %xmm3     # xmm3 = p[j+1] - p[j-1]
	comisd $-0.0, %xmm3
	jns .Ld1_pos
	# Negate
	movapd %xmm3, %xmm4
	andpd $0x8000000000000000, %xmm4
	xorpd %xmm4, %xmm3
.Ld1_pos:
	# xmm3 = d1 = |p[j+1] - p[j-1]|

	# p[j-2]: cell j-2, field 4, offset = 56*(j+1) + 32
	movq %r11, %rax
	addq $1, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $32, %rax
	addq %r14, %rax
	movsd (%rax), %xmm4    # xmm4 = p[j-2]

	# p[j+2]: cell j+2, field 4, offset = 56*(j+5) + 32
	movq %r11, %rax
	addq $5, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $32, %rax
	addq %r14, %rax
	movsd (%rax), %xmm5    # xmm5 = p[j+2]

	# d2 = |p[j+2] - p[j-2]|
	movsd %xmm5, %xmm6
	subsd %xmm4, %xmm6     # xmm6 = p[j+2] - p[j-2]
	comisd $-0.0, %xmm6
	jns .Ld2_pos
	movapd %xmm6, %xmm7
	andpd $0x8000000000000000, %xmm7
	xorpd %xmm7, %xmm6
.Ld2_pos:
	# xmm6 = d2 = |p[j+2] - p[j-2]|

	# denom2 = max(d2, 1e-99)
	movsd -8(%rbp), %xmm7
	maxsd %xmm7, %xmm6     # xmm6 = max(d2, 1e-99)

	# beta = d1 / denom2
	movsd %xmm3, %xmm7
	divsd %xmm6, %xmm7     # xmm7 = beta

	# gamma[j]: cell j, field 5, offset = 56*(j+3) + 40
	movq %r11, %rax
	addq $3, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $40, %rax
	addq %r14, %rax
	movsd (%rax), %xmm8    # xmm8 = gamma[j]

	# p[j]: cell j, field 4, offset = 56*(j+3) + 32
	movq %r11, %rax
	addq $3, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $32, %rax
	addq %r14, %rax
	movsd (%rax), %xmm9    # xmm9 = p[j]

	# z = d1 / (gamma[j] * p[j])
	movsd %xmm8, %xmm10
	mulsd %xmm9, %xmm10    # xmm10 = gamma[j] * p[j]
	movsd %xmm3, %xmm11
	divsd %xmm10, %xmm11   # xmm11 = z

	# u[j-1]: cell j-1, field 1 (x-velocity), offset = 56*(j+2) + 8
	movq %r11, %rax
	addq $2, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $8, %rax
	addq %r14, %rax
	movsd (%rax), %xmm12   # xmm12 = u[j-1]

	# u[j+1]: cell j+1, field 1, offset = 56*(j+4) + 8
	movq %r11, %rax
	addq $4, %rax
	movl $56, %ecx
	imulq %rcx, %rax
	addq $8, %rax
	addq %r14, %rax
	movsd (%rax), %xmm13   # xmm13 = u[j+1]

	# f1 = max(0, min(1, (0.85 - beta) / 0.1))
	# (0.85 - beta) / 0.1 = (0.85 - beta) * 10
	movsd -16(%rbp), %xmm14
	subsd %xmm7, %xmm14    # xmm14 = 0.85 - beta
	movsd -56(%rbp), %xmm15
	mulsd %xmm15, %xmm14   # xmm14 = (0.85 - beta) * 10

	# Clamp to [0, 1]: f1 = max(0, min(1, xmm14))
	# First min with 1
	movsd -40(%rbp), %xmm16
	minsd %xmm16, %xmm14   # xmm14 = min(1, val)
	# Then max with 0: if xmm14 < 0, set to 0
	comisd -48(%rbp), %xmm14
	jns .Lf1_nonneg
	movsd -48(%rbp), %xmm14
.Lf1_nonneg:
	# xmm14 = f1

	# Check if u[j+1] < u[j-1]
	comisd %xmm12, %xmm13   # compare u[j+1] < u[j-1]
	jnc .Lelse_branch

	# Less branch: f2 = max(0, min(1, (0.75 - z) / 0.5))
	# (0.75 - z) / 0.5 = (0.75 - z) * 2
	movsd -24(%rbp), %xmm15
	subsd %xmm11, %xmm15   # xmm15 = 0.75 - z
	movsd -64(%rbp), %xmm16
	mulsd %xmm16, %xmm15   # xmm15 = (0.75 - z) * 2

	# Clamp to [0, 1]
	movsd -40(%rbp), %xmm17
	minsd %xmm17, %xmm15   # xmm15 = min(1, val)
	comisd -48(%rbp), %xmm15
	jns .Lf2_nonneg
	movsd -48(%rbp), %xmm15
.Lf2_nonneg:
	# xmm15 = f2
	# f = max(f1, f2)
	maxsd %xmm15, %xmm14   # xmm14 = f = max(f1, f2)
	jmp .Ldone_f

.Lelse_branch:
	# f = 1.0
	movsd -40(%rbp), %xmm14

.Ldone_f:
	# xmm14 = f
	# m = min(m, f)
	minsd %xmm14, %xmm0    # xmm0 = m = min(m, f)

	# Next j iteration
	addq $1, %r10
	cmpq $3, %r10
	jne .Linner_loop

	# Store flat[i] = m
	movq %r12, %rax
	shlq $3, %rax          # rax = i * 8
	addq %r13, %rax
	movsd %xmm0, (%rax)

	# Next i
	addq $1, %r12
	jmp .Lloop_start

.Ldone:
	movq %rbp, %rsp
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	popq %rbp
	ret

	.size spark_flattening, .-spark_flattening
