	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.align 16

spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# %rdi = n
	# %rsi = q
	# %rdx = tiny (as pointer? No, it's a double, so it's in %xmm2)
	# %rcx = shock
	
	# Wait, in System V ABI, for double arguments:
	# 1st integer/pointer arg: %rdi
	# 2nd integer/pointer arg: %rsi
	# 3rd double arg: %xmm0
	# 4th integer/pointer arg: %rdx
	# But the function signature is: spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# Let's re-check the ABI for x86-64 System V:
	# Arguments are passed in registers in the following order:
	# %rdi, %rsi, %rdx, %rcx, %r8, %r9 for integer/pointer args
	# %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7 for SSE registers
	# The allocation is done in parallel: each argument goes to the next available register in its category.
	# So:
	# arg1 (n, long) -> %rdi
	# arg2 (q, pointer) -> %rsi
	# arg3 (tiny, double) -> %xmm0
	# arg4 (shock, pointer) -> %rdx
	# So:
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
	# We'll need several xmm registers for computation

	# Save tiny
	movsd %xmm0, -8(%rbp)  # save tiny

	mov %rdi, %r12         # n
	mov %rsi, %r13         # q
	mov %rdx, %r14         # shock

	# If n <= 0, return
	cmp $0, %r12
	le .Ldone

	# Pre-compute c[j] for j = -1 .. n
	# We need c array of size n+2
	# c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
	# q layout: q[7*(i+1)+v]
	# Cell i corresponds to index i+1 in the "numbering" -1..n
	# So for cell number j (from -1 to n), the base index in q is 7*(j+1)
	# density: q[7*(j+1)+0]
	# x-vel: q[7*(j+1)+1]
	# y-vel: q[7*(j+1)+2]
	# z-vel: q[7*(j+1)+3]
	# pressure: q[7*(j+1)+4]
	# gamma: q[7*(j+1)+5]
	# internal energy: q[7*(j+1)+6]

	# We'll store c values in a local array on the stack.
	# Size: (n+2) * 8 bytes. n can be large, so we can't easily alloca without calls.
	# Alternative: recompute c on the fly in the main loop.
	# For each i, we need c[i-1], c[i], c[i+1].
	# We can compute c for cells i-1, i, i+1 on the fly.
	# This avoids allocating an array of size n+2.

	# Let's go with on-the-fly computation.
	# Main loop: for i = 0 to n-1
	mov $0, %r15          # i

.Lloop:
	cmp %r15, %r12
	jge .Ldone

	# For cell i, we need:
	# Cell i-1, i, i+1
	# Their indices in q: 7*(i-1+1), 7*(i+1), 7*(i+1+1) = 7*i, 7*(i+1), 7*(i+2)
	# Let's compute:
	# base_i_minus_1 = q + 7*i*8
	# base_i = q + 7*(i+1)*8
	# base_i_plus_1 = q + 7*(i+2)*8

	# Compute base addresses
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

	# Now compute c for each of the 3 cells
	# c = sqrt(gamma * p / max(rho, tiny))
	# For cell i-1: rho at rcx+0, p at rcx+32, gamma at rcx+40
	# For cell i: rho at rbx+0, p at rbx+32, gamma at rbx+40
	# For cell i+1: rho at r11+0, p at r11+32, gamma at r11+40

	movsd -8(%rbp), %xmm0   # load tiny

	# c[i-1]
	movsd 0(%rcx), %xmm1    # rho[i-1]
	maxsd %xmm0, %xmm1       # max(rho[i-1], tiny)
	movsd 32(%rcx), %xmm2   # p[i-1]
	movsd 40(%rcx), %xmm3   # gamma[i-1]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm4     # c[i-1]

	# c[i]
	movsd 0(%rbx), %xmm1    # rho[i]
	maxsd %xmm0, %xmm1       # max(rho[i], tiny)
	movsd 32(%rbx), %xmm2   # p[i]
	movsd 40(%rbx), %xmm3   # gamma[i]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm5     # c[i]

	# c[i+1]
	movsd 0(%r11), %xmm1    # rho[i+1]
	maxsd %xmm0, %xmm1       # max(rho[i+1], tiny)
	movsd 32(%r11), %xmm2   # p[i+1]
	movsd 40(%r11), %xmm3   # gamma[i+1]
	mulsd %xmm3, %xmm2      # gamma * p
	divsd %xmm1, %xmm2      # (gamma*p)/max(rho,tiny)
	sqrtsd %xmm2, %xmm6     # c[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	# p[i-1] = rcx+32, p[i] = rbx+32, p[i+1] = r11+32
	movsd 32(%rcx), %xmm1
	movsd 32(%rbx), %xmm2
	minsd %xmm2, %xmm1       # xmm1 = min(p[i-1], p[i])
	movsd 32(%r11), %xmm2
	minsd %xmm2, %xmm1       # xmm1 = pmin

	# cmin = min(c[i-1], c[i], c[i+1])
	# c[i-1] in xmm4, c[i] in xmm5, c[i+1] in xmm6
	movsd %xmm4, %xmm2
	minsd %xmm5, %xmm2       # xmm2 = min(c[i-1], c[i])
	minsd %xmm6, %xmm2       # xmm2 = cmin

	# div = 0.5 * (u[i+1] - u[i-1])
	# u[i-1] = x-vel at rcx+8
	# u[i+1] = x-vel at r11+8
	movsd 8(%rcx), %xmm1
	movsd 8(%r11), %xmm2
	subsd %xmm1, %xmm2       # xmm2 = u[i+1] - u[i-1]
	movsd $0.5, %xmm3
	mulsd %xmm3, %xmm2       # div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	# p[i-1] = rcx+32, p[i+1] = r11+32
	movsd 32(%rcx), %xmm1
	movsd 32(%r11), %xmm2
	subsd %xmm1, %xmm2       # xmm2 = p[i+1] - p[i-1]
	movsd $0.5, %xmm1
	mulsd %xmm1, %xmm2       # 0.5 * (p[i+1] - p[i-1])
	# Absolute value: clear sign bit
	movq %xmm2, %rax
	and $-9223372036854775808, %rax  # Clear sign bit (0x8000000000000000 = -2^63)
	movq %rax, %xmm2         # grad = |...|

	# Check: grad >= 0.5 * pmin
	# 0.5 * pmin:
	movsd $0.5, %xmm1
	mulsd %xmm1, %xmm3       # wait, pmin was in xmm1, but we overwrote it
	# Let's recompute pmin or save it
	# Actually, let me redo this more carefully

	# Recompute pmin
	movsd 32(%rcx), %xmm1
	movsd 32(%rbx), %xmm2
	minsd %xmm2, %xmm1
	movsd 32(%r11), %xmm2
	minsd %xmm2, %xmm1       # xmm1 = pmin

	# 0.5 * pmin
	movsd $0.5, %xmm2
	mulsd %xmm2, %xmm1       # xmm1 = 0.5 * pmin

	# grad (in xmm2) >= xmm1?
	# Use ucomisd
	ucomisd %xmm1, %xmm2
	jb .Lno_shock

	# Check: -(0.1 * cmin) >= div
	# cmin was in xmm2, but we overwrote it. Recompute.
	# c[i-1] in xmm4, c[i] in xmm5, c[i+1] in xmm6
	movsd %xmm4, %xmm2
	minsd %xmm5, %xmm2
	minsd %xmm6, %xmm2       # xmm2 = cmin

	# 0.1 * cmin
	movsd $0.1, %xmm1
	mulsd %xmm1, %xmm2       # xmm2 = 0.1 * cmin

	# -0.1 * cmin: negate
	xorpd %xmm2, %xmm2       # this sets to -0.0 if xmm2 was 0, but we need actual negation
	# Actually, xor with 0x8000000000000000
	movq %xmm2, %rax
	xor $-9223372036854775808, %rax
	movq %rax, %xmm2         # xmm2 = -(0.1 * cmin)

	# Check: xmm2 >= div (div in xmm3? No, div was in xmm2, overwrote)
	# Recompute div
	movsd 8(%rcx), %xmm1
	movsd 8(%r11), %xmm3
	subsd %xmm1, %xmm3       # xmm3 = u[i+1] - u[i-1]
	movsd $0.5, %xmm1
	mulsd %xmm1, %xmm3       # div

	# Check: -(0.1*cmin) >= div, i.e., xmm2 >= xmm3
	ucomisd %xmm3, %xmm2
	jb .Lno_shock

	# Both conditions true: shock[i] = 1
	movq $1, 8(%r14, %r15)
	jmp .Lnext

.Lno_shock:
	movq $0, 8(%r14, %r15)

.Lnext:
	add $1, %r15
	jmp .Lloop

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
