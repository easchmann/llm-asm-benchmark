	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.align 16

spark_shockdetect:
	# Arguments (System V x86-64):
	# %rdi = n
	# %rsi = q
	# %xmm0 = tiny (3rd arg, double)
	# %rdx = shock

	# Prologue: push registers we will clobber
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save tiny in %xmm1
	movsd	%xmm0, %xmm1

	# n is in %rdi
	movq	%rdi, %r12       # r12 = n
	cmpq	$0, %r12
	je	.Lend_func        # n <= 0, do nothing

	# shock pointer
	movq	%rdx, %rbx       # rbx = shock

	# We need to allocate space for c[-1..n], which is n+2 doubles.
	# Size = 8 * (n + 2) bytes
	# Align stack to 16 bytes before allocating
	movq	%rsp, %r15       # save original rsp
	andq	$-16, %rsp       # align to 16
	movq	%r12, %rax
	addq	$2, %rax          # rax = n + 2
	movq	%rax, %rcx
	shlq	$3, %rcx          # rcx = 8*(n+2)
	movq	%rcx, %r13         # r13 = size of c array in bytes
	subq	%rcx, %rsp         # allocate space; rsp points to start of c array

	# Precompute c[j] for j = -1 to n
	# c[j] = sqrt(gamma * p / max(rho, tiny))
	# c[j] is stored at (%rsp + 8*(j+1))
	movq	$-1, %rax         # rax = j
.Lc_loop:
	# Compute offset for cell j in q: (j+1)*56
	movq	%rax, %rcx
	addq	$1, %rcx          # rcx = j+1
	imulq	$56, %rcx        # rcx = (j+1)*56
	addq	%rsi, %rcx        # rcx = &q[(j+1)*7] = pointer to first double of cell j

	# Load rho, p, gamma
	movsd	0(%rcx), %xmm2   # xmm2 = rho
	movsd	32(%rcx), %xmm3  # xmm3 = p
	movsd	40(%rcx), %xmm4  # xmm4 = gamma

	# c = sqrt(gamma * p / max(rho, tiny))
	# tiny is in %xmm1
	maxsd	%xmm1, %xmm2     # xmm2 = max(rho, tiny)
	mulsd	%xmm4, %xmm3     # xmm3 = gamma * p
	divsd	%xmm2, %xmm3     # xmm3 = (gamma*p) / max(rho, tiny)
	sqrtsd	%xmm3, %xmm3    # xmm3 = c[j]

	# Store c[j] at (%rsp + 8*(j+1))
	movq	%rax, %rcx
	addq	$1, %rcx          # rcx = j+1
	shlq	$3, %rcx          # rcx = 8*(j+1)
	movsd	%xmm3, (%rsp, %rcx, 1)

	# Increment j
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Lc_loop

	# Now process each cell i = 0 to n-1
	movq	$0, %r14         # r14 = i
.Lmain_loop:
	# For cell i:
	# p[i-1] at q + i*56 + 32
	# p[i]   at q + (i+1)*56 + 32
	# p[i+1] at q + (i+2)*56 + 32
	# u[i-1] at q + i*56 + 8
	# u[i+1] at q + (i+2)*56 + 8
	# c[i-1] at rsp + 8*i
	# c[i]   at rsp + 8*(i+1)
	# c[i+1] at rsp + 8*(i+2)

	# Compute base offsets
	movq	%r14, %rcx
	imulq	$56, %rcx        # rcx = i*56

	# Load p[i-1]
	movsd	32(%rsi, %rcx, 1), %xmm2   # xmm2 = p[i-1]
	# Load p[i]
	movq	%r14, %r15
	addq	$1, %r15          # r15 = i+1
	imulq	$56, %r15        # r15 = (i+1)*56
	movsd	32(%rsi, %r15, 1), %xmm3   # xmm3 = p[i]
	# Load p[i+1]
	addq	$1, %r15          # r15 = (i+2)*56
	movsd	32(%rsi, %r15, 1), %xmm4   # xmm4 = p[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	minsd	%xmm3, %xmm2     # xmm2 = min(p[i-1], p[i])
	minsd	%xmm4, %xmm2     # xmm2 = pmin

	# Load c[i-1], c[i], c[i+1]
	movq	%r14, %rcx
	shlq	$3, %rcx          # rcx = i*8
	movsd	(%rsp, %rcx, 1), %xmm5     # xmm5 = c[i-1]
	movq	%r14, %rcx
	addq	$1, %rcx
	shlq	$3, %rcx          # rcx = (i+1)*8
	movsd	(%rsp, %rcx, 1), %xmm6     # xmm6 = c[i]
	movq	%r14, %rcx
	addq	$2, %rcx
	shlq	$3, %rcx          # rcx = (i+2)*8
	movsd	(%rsp, %rcx, 1), %xmm7     # xmm7 = c[i+1]

	# cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm6, %xmm5     # xmm5 = min(c[i-1], c[i])
	minsd	%xmm7, %xmm5     # xmm5 = cmin

	# Load u[i-1] and u[i+1]
	movsd	8(%rsi, %rcx, 1), %xmm8    # Wait, rcx was used for (i+2)*8, we need i*56 for u[i-1]
	# Let me redo: we need u[i-1] at q + i*56 + 8 and u[i+1] at q + (i+2)*56 + 8
	# We have i*56 in... let's reload
	movq	%r14, %rcx
	imulq	$56, %rcx        # rcx = i*56
	movsd	8(%rsi, %rcx, 1), %xmm8    # xmm8 = u[i-1]
	# u[i+1] is at (i+2)*56 + 8
	movq	%r14, %rcx
	addq	$2, %rcx
	imulq	$56, %rcx        # rcx = (i+2)*56
	movsd	8(%rsi, %rcx, 1), %xmm9    # xmm9 = u[i+1]

	# div = 0.5 * (u[i+1] - u[i-1])
	subsd	%xmm8, %xmm9     # xmm9 = u[i+1] - u[i-1]
	mulsd	.Lhalf, %xmm9    # xmm9 = 0.5 * (u[i+1] - u[i-1]) = div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	# We have p[i-1] in xmm2? No, xmm2 is pmin now. Let me reload.
	# Actually, we can reload p[i-1] and p[i+1]
	movq	%r14, %rcx
	imulq	$56, %rcx        # rcx = i*56
	movsd	32(%rsi, %rcx, 1), %xmm8   # xmm8 = p[i-1]
	movq	%r14, %rcx
	addq	$2, %rcx
	imulq	$56, %rcx        # rcx = (i+2)*56
	movsd	32(%rsi, %rcx, 1), %xmm10  # xmm10 = p[i+1]
	subsd	%xmm8, %xmm10    # xmm10 = p[i+1] - p[i-1]
	mulsd	.Lhalf, %xmm10   # xmm10 = 0.5 * (p[i+1] - p[i-1])
	# abs: clear sign bit
	movdqa	.Labs_mask, %xmm11
	andpd	%xmm11, %xmm10   # xmm10 = |0.5*(p[i+1]-p[i-1])| = grad

	# Condition 1: grad >= 0.5 * pmin
	mulsd	.Lhalf, %xmm2    # xmm2 = 0.5 * pmin
	ucomisd	%xmm2, %xmm10  # compare grad (xmm10) with 0.5*pmin (xmm2)
	jb	.Lno_shock           # if grad < 0.5*pmin, no shock

	# Condition 2: -(0.1 * cmin) >= div
	# cmin is in xmm5
	movsd	.Lone_tenth, %xmm11
	mulsd	%xmm5, %xmm11    # xmm11 = 0.1 * cmin
	# Negate: flip sign bit
	movdqa	.Lsign_mask, %xmm12
	xorpd	%xmm12, %xmm11   # xmm11 = -(0.1 * cmin)
	# Check: xmm11 >= xmm9 (div)
	ucomisd	%xmm9, %xmm11  # compare xmm11 with div (xmm9)
	jb	.Lno_shock           # if xmm11 < div, no shock

	# Both conditions met: shock[i] = 1
	movq	$1, (%rbx, %r14, 8)
	jmp	.Lend_loop

.Lno_shock:
	movq	$0, (%rbx, %r14, 8)

.Lend_loop:
	addq	$1, %r14
	cmpq	%r12, %r14
	jl	.Lmain_loop

.Lend_func:
	# Restore stack
	movq	%r15, %rsp
	# Pop registers
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align 8
.Lhalf:
	.double	0.5
.Lone_tenth:
	.double	0.1
.Labs_mask:
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lsign_mask:
	.quad	0x8000000000000000, 0x8000000000000000
