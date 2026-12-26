	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.align 16

	# Constants
	.section .rodata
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
	mov %rsp, %rbp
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
	# Cell i-1: j = i-1, base = q + 7*i*8
	# Cell i:   j = i,   base = q + 7*(i+1)*8
	# Cell i+1: j = i+1, base = q + 7*(i+2)*8

	mov %r15, %rax
	mov $56, %rcx
	imul %rax, %rcx       # rcx = i * 56
	add %r13, %rcx        # rcx = &q[7*i] = base of cell i-1

	mov %r15, %rax
	add $1, %rax
	mov $56, %rbx
	imul %rax, %rbx       # rbx = (i+1) * 56
	add %r13, %rbx        # rbx = &q[7*(i+1)] = base of cell i

	mov %r15, %rax
	add $2, %rax
	mov $56, %r11
	imul %rax, %r11       # r11 = (i+2) * 56
	add %r13, %r11        # r11 = &q[7*(i+2)] = base of cell i+1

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
	movsd %xmm4, %xmm2
	minsd %xmm5, %xmm2       # min(c[i-1], c[i])
	minsd %xmm6, %xmm2       # cmin in xmm2

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd 8(%rcx), %xmm1     # u[i-1]
	movsd 8(%r11), %xmm3     # u[i+1]
	subsd %xmm1, %xmm3       # u[i+1] - u[i-1]
	movsd .Lconst_half, %xmm1
	mulsd %xmm1, %xmm3       # div in xmm3

	# grad = |0.5 * (p[i+1] - p[i-1])|
	movsd 32(%rcx), %xmm1    # p[i-1]
	movsd 32(%r11), %xmm2    # p[i+1]
	subsd %xmm1, %xmm2       # p[i+1] - p[i-1]
	movsd .Lconst_half, %xmm1
	mulsd %xmm1, %xmm2       # 0.5 * (p[i+1] - p[i-1])
	# Take absolute value: clear sign bit
	movq %xmm2, %rax
	andq .Lconst_signbit, %rax
	movq %rax, %xmm2         # grad in xmm2 (non-negative)

	# Check 1: grad >= 0.5 * pmin
	# pmin in xmm1
	movsd .Lconst_half, %xmm3
	mulsd %xmm1, %xmm3       # 0.5 * pmin in xmm3

	ucomisd %xmm3, %xmm2     # compare grad (xmm2) with 0.5*pmin (xmm3)
	jb .Lno_shock             # if grad < 0.5*pmin, no shock

	# Check 2: -(0.1 * cmin) >= div
	# cmin in xmm2... wait, we need cmin again. It's still in xmm2? No, xmm2 was reused.
	# Let me re-check: after cmin computation, xmm2 = cmin. Then we used xmm2 for grad computation.
	# So we need to recompute cmin or save it.

	# Recompute cmin
	movsd %xmm4, %xmm1
	minsd %xmm5, %xmm1
	minsd %xmm6, %xmm1       # cmin in xmm1

	# 0.1 * cmin
	movsd .Lconst_tenth, %xmm3
	mulsd %xmm1, %xmm3       # 0.1 * cmin in xmm3

	# Negate: -0.1 * cmin
	# Use sign flip: xor with sign bit
	movq %xmm3, %rax
	xorq .Lconst_signbit, %rax
	movq %rax, %xmm3         # -0.1 * cmin in xmm3

	# div is in xmm3? No, div was in xmm3 but we overwrote it.
	# Let me re-check register usage...
	# After computing div: xmm3 = div
	# Then for grad: xmm2 = p[i+1]-p[i-1], xmm1 = 0.5, xmm2 = grad
	# Then: xmm3 = 0.5*pmin
	# Now: xmm3 = 0.1*cmin, then xmm3 = -0.1*cmin
	# So div is lost. Recompute div.

	# Recompute div = 0.5 * (u[i+1] - u[i-1])
	movsd 8(%rcx), %xmm1     # u[i-1]
	movsd 8(%r11), %xmm2     # u[i+1]
	subsd %xmm1, %xmm2       # u[i+1] - u[i-1]
	movsd .Lconst_half, %xmm1
	mulsd %xmm1, %xmm2       # div in xmm2

	# Check: -(0.1*cmin) >= div, i.e., xmm3 >= xmm2
	ucomisd %xmm2, %xmm3     # compare -0.1*cmin (xmm3) with div (xmm2)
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
