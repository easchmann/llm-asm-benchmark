	.section .text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16
spark_flattening:
	# void spark_flattening(long n, const double *q, double *flat)
	# rdi = n
	# rsi = q
	# rdx = flat
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax

	# Save arguments in callee-saved registers
	movq	%rsi, %r12   # r12 = q
	movq	%rdx, %r13   # r13 = flat
	movq	%rdi, %r14   # r14 = n

	# Check n
	cmpq	$0, %r14
	je	.Ldone

	# Loop counter
	movq	$0, %r15

.Lloop:
	# r15 = i (0 to n-1)
	# Compute flat[i] = min of values for j = i-1, i, i+1
	# Initialize min to 1.0
	movsd	.Lconst_1.0, %xmm0

	# Compute for j = i-1
	movq	%r15, %rbx
	subq	$1, %rbx    # rbx = i-1

	# Compute base address for j
	# offset_in_q = (j + 3) * 56 = (i + 2) * 56
	movq	%r15, %rax
	addq	$2, %rax     # rax = i + 2
	imulq	$56, %rax
	addq	%r12, %rax   # rax = q + (i+2)*56

	# Load values for j
	# p[j-2] at rax - 112
	# p[j-1] at rax - 56
	# p[j]   at rax + 32
	# p[j+1] at rax + 88
	# p[j+2] at rax + 144
	# gamma[j] at rax + 40
	# vx[j-1] at rax - 48
	# vx[j+1] at rax + 64

	movsd	-112(%rax), %xmm1   # p[j-2]
	movsd	-56(%rax), %xmm2    # p[j-1]
	movsd	32(%rax), %xmm3     # p[j]
	movsd	88(%rax), %xmm4     # p[j+1]
	movsd	144(%rax), %xmm5    # p[j+2]
	movsd	40(%rax), %xmm6     # gamma[j]
	movsd	-48(%rax), %xmm7    # vx[j-1]
	movsd	64(%rax), %xmm8     # vx[j+1]

	# d = |p[j+1] - p[j-1]|
	movsd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	# abs: clear sign bit
	movsd	%xmm9, %xmm10
	andpd	.Lsign_mask, %xmm10  # xmm10 = d

	# denom = max(|p[j+2] - p[j-2]|, 1e-99)
	movsd	%xmm5, %xmm11
	subsd	%xmm1, %xmm11
	movsd	%xmm11, %xmm12
	andpd	.Lsign_mask, %xmm12  # |p[j+2]-p[j-2]|
	movsd	.Lconst_1e_99, %xmm13
	maxsd	%xmm13, %xmm12       # xmm12 = denom

	# beta = d / denom
	movsd	%xmm10, %xmm13
	divsd	%xmm12, %xmm13       # xmm13 = beta

	# z = d / (gamma * p[j])
	movsd	%xmm6, %xmm14
	mulsd	%xmm3, %xmm14        # gamma * p[j]
	movsd	%xmm10, %xmm15
	divsd	%xmm14, %xmm15       # xmm15 = z

	# Check if vx[j+1] < vx[j-1]
	comisd	%xmm7, %xmm8
	jnl	.Lskip_j

	# Compute val1 = clamp((0.85 - beta) / 0.10, 0, 1)
	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm13, %xmm14       # 0.85 - beta
	movsd	.Lconst_0.10, %xmm11
	divsd	%xmm11, %xmm14       # (0.85-beta)/0.10
	# Clamp to [0,1]
	movsd	.Lconst_0.0, %xmm11
	maxsd	%xmm11, %xmm14       # max(0, ...)
	movsd	.Lconst_1.0, %xmm11
	minsd	%xmm11, %xmm14       # min(1, ...) = val1

	# Compute val2 = min((0.75 - z) / 0.50, 1)
	movsd	.Lconst_0.75, %xmm11
	subsd	%xmm15, %xmm11       # 0.75 - z
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm11       # (0.75-z)/0.50
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm11       # val2

	# result = max(val1, val2)
	maxsd	%xmm11, %xmm14       # xmm14 = max(val1, val2)

	# Update min
	minsd	%xmm14, %xmm0        # xmm0 = min(xmm0, result)

.Lskip_j:
	# Compute for j = i
	movq	%r15, %rax
	imulq	$56, %rax
	addq	%r12, %rax   # rax = q + i*56

	# Load values for j=i
	movsd	-112(%rax), %xmm1   # p[i-2]
	movsd	-56(%rax), %xmm2    # p[i-1]
	movsd	32(%rax), %xmm3     # p[i]
	movsd	88(%rax), %xmm4     # p[i+1]
	movsd	144(%rax), %xmm5    # p[i+2]
	movsd	40(%rax), %xmm6     # gamma[i]
	movsd	-48(%rax), %xmm7    # vx[i-1]
	movsd	64(%rax), %xmm8     # vx[i+1]

	# d = |p[i+1] - p[i-1]|
	movsd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	movsd	%xmm9, %xmm10
	andpd	.Lsign_mask, %xmm10  # d

	# denom = max(|p[i+2] - p[i-2]|, 1e-99)
	movsd	%xmm5, %xmm11
	subsd	%xmm1, %xmm11
	movsd	%xmm11, %xmm12
	andpd	.Lsign_mask, %xmm12  # |p[i+2]-p[i-2]|
	movsd	.Lconst_1e_99, %xmm13
	maxsd	%xmm13, %xmm12       # denom

	# beta = d / denom
	movsd	%xmm10, %xmm13
	divsd	%xmm12, %xmm13       # beta

	# z = d / (gamma * p[i])
	movsd	%xmm6, %xmm14
	mulsd	%xmm3, %xmm14        # gamma * p[i]
	movsd	%xmm10, %xmm15
	divsd	%xmm14, %xmm15       # z

	# Check if vx[i+1] < vx[i-1]
	comisd	%xmm7, %xmm8
	jnl	.Lskip_i

	# Compute val1
	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm13, %xmm14
	movsd	.Lconst_0.10, %xmm11
	divsd	%xmm11, %xmm14
	movsd	.Lconst_0.0, %xmm11
	maxsd	%xmm11, %xmm14
	movsd	.Lconst_1.0, %xmm11
	minsd	%xmm11, %xmm14

	# Compute val2
	movsd	.Lconst_0.75, %xmm11
	subsd	%xmm15, %xmm11
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm11
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm11

	# result = max(val1, val2)
	maxsd	%xmm11, %xmm14

	# Update min
	minsd	%xmm14, %xmm0

.Lskip_i:
	# Compute for j = i+1
	movq	%r15, %rax
	addq	$1, %rax       # rax = i+1
	imulq	$56, %rax
	addq	%r12, %rax   # rax = q + (i+1)*56

	# Load values for j=i+1
	movsd	-112(%rax), %xmm1   # p[i-1]
	movsd	-56(%rax), %xmm2    # p[i]
	movsd	32(%rax), %xmm3     # p[i+1]
	movsd	88(%rax), %xmm4     # p[i+2]
	movsd	144(%rax), %xmm5    # p[i+3]
	movsd	40(%rax), %xmm6     # gamma[i+1]
	movsd	-48(%rax), %xmm7    # vx[i]
	movsd	64(%rax), %xmm8     # vx[i+2]

	# d = |p[i+2] - p[i]|
	movsd	%xmm4, %xmm9
	subsd	%xmm2, %xmm9
	movsd	%xmm9, %xmm10
	andpd	.Lsign_mask, %xmm10  # d

	# denom = max(|p[i+3] - p[i-1]|, 1e-99)
	movsd	%xmm5, %xmm11
	subsd	%xmm1, %xmm11
	movsd	%xmm11, %xmm12
	andpd	.Lsign_mask, %xmm12  # |p[i+3]-p[i-1]|
	movsd	.Lconst_1e_99, %xmm13
	maxsd	%xmm13, %xmm12       # denom

	# beta = d / denom
	movsd	%xmm10, %xmm13
	divsd	%xmm12, %xmm13       # beta

	# z = d / (gamma * p[i+1])
	movsd	%xmm6, %xmm14
	mulsd	%xmm3, %xmm14        # gamma * p[i+1]
	movsd	%xmm10, %xmm15
	divsd	%xmm14, %xmm15       # z

	# Check if vx[i+2] < vx[i]
	comisd	%xmm7, %xmm8
	jnl	.Lskip_ip1

	# Compute val1
	movsd	.Lconst_0.85, %xmm14
	subsd	%xmm13, %xmm14
	movsd	.Lconst_0.10, %xmm11
	divsd	%xmm11, %xmm14
	movsd	.Lconst_0.0, %xmm11
	maxsd	%xmm11, %xmm14
	movsd	.Lconst_1.0, %xmm11
	minsd	%xmm11, %xmm14

	# Compute val2
	movsd	.Lconst_0.75, %xmm11
	subsd	%xmm15, %xmm11
	movsd	.Lconst_0.50, %xmm12
	divsd	%xmm12, %xmm11
	movsd	.Lconst_1.0, %xmm12
	minsd	%xmm12, %xmm11

	# result = max(val1, val2)
	maxsd	%xmm11, %xmm14

	# Update min
	minsd	%xmm14, %xmm0

.Lskip_ip1:
	# Store flat[i] = xmm0
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	%xmm0, (%rax)

	# Next iteration
	addq	$1, %r15
	cmpq	%r14, %r15
	jl	.Lloop

.Ldone:
	popq	%rax
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
	.align 8
.Lconst_0.85:
	.double	0.85
.Lconst_0.75:
	.double	0.75
.Lconst_0.25:
	.double	0.25
.Lconst_1.0:
	.double	1.0
.Lconst_0.0:
	.double	0.0
.Lconst_0.10:
	.double	0.10
.Lconst_0.50:
	.double	0.50
.Lconst_1e_99:
	.double	1e-99
.Lsign_mask:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF

	.section .note.GNU-stack, "", @progbits
