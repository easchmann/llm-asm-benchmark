	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.align 16

	# Constants
	.section .rodata
	.align 8
.Lconst_half:
	.long 0
	.long 0x3FE0000000000000	# 0.5
.Lconst_tenth:
	.long 0
	.long 0x3FB999999999999A	# 0.1
.Lconst_signbit:
	.quad 0x8000000000000000	# sign bit for doubles
	.section .text

spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# %rdi = n
	# %rsi = q
	# %xmm0 = tiny
	# %rdx = shock

	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r11

	# Save tiny
	movsd %xmm0, -8(%rbp)

	mov %rdi, %r12         # n
	mov %rsi, %r13         # q
	mov %rdx, %r14         # shock

	# If n <= 0, return
	cmp $0, %r12
	jle .Ldone

	# Main loop: for i = 0 to n-1
	mov $0, %r15          # i

.Lloop:
	cmp %r15, %r12
	jge .Ldone

	# Compute base addresses for cells i-1, i, i+1
	# Cell j (numbered -1 to n) has base at q + 7*(j+1)*8
	# q[7*(i+1)+v] means:
	#   cell index i corresponds to physical index (i+1) in the array
	#   so cell i base = q + 7*(i+1)*8 = q + 56*(i+1)
	#   cell (i-1) base = q + 7*((i-1)+1)*8 = q + 7*i*8 = q + 56*i
	#   cell (i+1) base = q + 7*((i+1)+1)*8 = q + 7*(i+2)*8 = q + 56*(i+2)

	# Cell i-1: base offset = 56*i
	mov %r15, %rax
	lea 8(%r13,%rax,8), %rcx   # rcx = q + 8 + 8*i = q + 8*(i+1) ... wait, let me recalculate
	# Actually: cell i-1 base = q + 56*i
	# We need: q + 56*i = q + 8*(7*i)
	# But we can't use scale 56. Let's compute 56*i = 8*(7*i) or 56*i = 56*i
	# Since 56 = 8*7, we can do: rax = i, then 56*i = 8*(7*i). But we can multiply by 7 first.
	# Alternative: compute 56*i directly using imul or shift/add.
	# Simpler: just compute offset = 56*i using general integer arithmetic, then add to q.

	# Let's use: offset56 = 56 * i
	# 56 * i = (64 - 8) * i = 64*i - 8*i = (i << 6) - (i << 3)
	# Or just use imul.

	# Cell i-1: base = q + 56*i
	mov %r15, %rax
	imul $56, %rax, %rax       # rax = 56*i
	lea (%r13, %rax), %rcx     # rcx = q + 56*i = base of cell i-1

	# Cell i: base = q + 56*(i+1)
	mov %r15, %rax
	add $1, %rax
	imul $56, %rax, %rax       # rax = 56*(i+1)
	lea (%r13, %rax), %rbx     # rbx = q + 56*(i+1) = base of cell i

	# Cell i+1: base = q + 56*(i+2)
	mov %r15, %rax
	add $2, %rax
	imul $56, %rax, %rax       # rax = 56*(i+2)
	lea (%r13, %rax), %r11     # r11 = q + 56*(i+2) = base of cell i+1

	# Load tiny
	movsd -8(%rbp), %xmm0

	# Compute c[i-1] = sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
	movsd 0(%rcx), %xmm1    # rho[i-1]
	maxsd %xmm0, %xmm1       # max(rho[i-1], tiny)
	movsd 32(%rcx), %xmm2   # p[i-1]
	movsd 40(%rcx), %xmm3   # gamma[i-1]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm4     # c[i-1]

	# Compute c[i] = sqrt(gamma[i] * p[i] / max(rho[i], tiny))
	movsd 0(%rbx), %xmm1    # rho[i]
	maxsd %xmm0, %xmm1       # max(rho[i], tiny)
	movsd 32(%rbx), %xmm2   # p[i]
	movsd 40(%rbx), %xmm3   # gamma[i]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm5     # c[i]

	# Compute c[i+1] = sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
	movsd 0(%r11), %xmm1    # rho[i+1]
	maxsd %xmm0, %xmm1       # max(rho[i+1], tiny)
	movsd 32(%r11), %xmm2   # p[i+1]
	movsd 40(%r11), %xmm3   # gamma[i+1]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm6     # c[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	movsd 32(%rcx), %xmm1   # p[i-1]
	movsd 32(%rbx), %xmm2   # p[i]
	minsd %xmm2, %xmm1       # xmm1 = min(p[i-1], p[i])
	movsd 32(%r11), %xmm2   # p[i+1]
	minsd %xmm2, %xmm1       # xmm1 = pmin

	# cmin = min(c[i-1], c[i], c[i+1])
	movapd %xmm4, %xmm2
	minsd %xmm5, %xmm2       # min(c[i-1], c[i])
	minsd %xmm6, %xmm2       # cmin in xmm2
	movapd %xmm2, %xmm7      # save cmin in xmm7

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd 8(%rcx), %xmm1     # u[i-1]
	movsd 8(%r11), %xmm3     # u[i+1]
	subsd %xmm1, %xmm3       # u[i+1] - u[i-1]
	movsd .Lconst_half, %xmm1
	mulsd %xmm1, %xmm3       # div in xmm3
	movapd %xmm3, %xmm8      # save div in xmm8

	# grad = |0.5 * (p[i+1] - p[i-1])|
	movsd 32(%rcx), %xmm1    # p[i-1]
	movsd 32(%r11), %xmm2    # p[i+1]
	subsd %xmm1, %xmm2       # p[i+1] - p[i-1]
	movsd .Lconst_half, %xmm1
	mulsd %xmm1, %xmm2       # 0.5 * (p[i+1] - p[i-1])
	# Take absolute value: clear sign bit
	movq %xmm2, %rax
	andn .Lconst_signbit, %rax, %rax  # clear sign bit
	movq %rax, %xmm2         # grad in xmm2 (non-negative)

	# Check 1: grad >= 0.5 * pmin
	# pmin in xmm1
	movsd .Lconst_half, %xmm3
	mulsd %xmm1, %xmm3       # 0.5 * pmin in xmm3

	ucomisd %xmm3, %xmm2     # compare grad (xmm2) with 0.5*pmin (xmm3)
	jb .Lno_shock             # if grad < 0.5*pmin, no shock

	# Check 2: -(0.1 * cmin) >= div
	# cmin in xmm7, div in xmm8
	movapd %xmm7, %xmm1
	movsd .Lconst_tenth, %xmm3
	mulsd %xmm1, %xmm3       # 0.1 * cmin in xmm3

	# Negate: -0.1 * cmin
	# Use sign flip: xor with sign bit
	movq %xmm3, %rax
	xorq .Lconst_signbit, %rax
	movq %rax, %xmm3         # -0.1 * cmin in xmm3

	# div is in xmm8
	ucomisd %xmm8, %xmm3     # compare -0.1*cmin (xmm3) with div (xmm8)
	jb .Lno_shock             # if -0.1*cmin < div, no shock

	# Both conditions true: shock[i] = 1
	movq $1, 8(%r14, %r15)
	jmp .Lnext

.Lno_shock:
	movq $0, 8(%r14, %r15)

.Lnext:
	add $1, %r15
	jmp .Lloop

.Ldone:
	pop %r11
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
