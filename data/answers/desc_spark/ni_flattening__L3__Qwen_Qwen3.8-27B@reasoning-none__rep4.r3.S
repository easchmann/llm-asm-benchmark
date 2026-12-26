	.text
	.globl ni_flattening
	.type ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat

ni_flattening:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12      # r12 = n
	mov %rsi, %rbx      # rbx = q
	mov %rdx, %r13      # r13 = flat
	mov $0, %r14        # r14 = i = 0

	# Pre-compute constants
	# 1e-99: 0x398BFD71F1F1F1F1
	mov $0x398BFD71F1F1F1F1, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm10   # xmm10 = 1e-99 (both halves)

	# 0.85: 0x3FEB333333333333
	mov $0x3FEB333333333333, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm11   # xmm11 = 0.85

	# 0.10: 0x3FB999999999999A
	mov $0x3FB999999999999A, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm12   # xmm12 = 0.10

	# 0.75: 0x3FE8000000000000
	mov $0x3FE8000000000000, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm13   # xmm13 = 0.75

	# 0.50: 0x3FE0000000000000
	mov $0x3FE0000000000000, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm14   # xmm14 = 0.50

	# 1.0: 0x3FF0000000000000
	mov $0x3FF0000000000000, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm0    # xmm0 = 1.0

	# 0.0
	xorpd %xmm1, %xmm1      # xmm1 = 0.0

	# Absolute value mask: 0x7FFFFFFFFFFFFFFF
	mov $0x7FFFFFFFFFFFFFFF, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm3    # xmm3 = abs mask

.Lloop_start:
	cmp %r14, %r12
	jge .Lloop_end

	# Compute base address for cell i in q array
	# q holds cells -2 to n+1, so cell i is at index (i+2) in the array
	# Each cell is 7 doubles = 56 bytes
	# Address = rbx + 56*(i+2) = rbx + 56*i + 112
	mov %r14, %rax
	imul $56, %rax
	add $112, %rax
	lea (%rbx, %rax), %rax   # rax = &q[7*(i+2)]

	# Load required values
	# Cell i:   base + 0 (density), +8 (vx), +16 (vy), +24 (vz), +32 (pressure), +40 (gamma), +48 (ie)
	# Cell i+1: base + 56 (density), +64 (vx), +72 (vy), +80 (vz), +88 (pressure), +96 (gamma), +104 (ie)
	# Cell i-1: base - 56 (density), -48 (vx), -40 (vy), -32 (vz), -24 (pressure), -16 (gamma), -8 (ie)
	# Cell i+2: base + 112 (density), +120 (vx), +128 (vy), +136 (vz), +144 (pressure), +152 (gamma), +160 (ie)
	# Cell i-2: base - 112 (density), -104 (vx), -96 (vy), -88 (vz), -80 (pressure), -72 (gamma), -64 (ie)

	movsd 32(%rax), %xmm4      # p_i
	movsd 88(%rax), %xmm5      # p_{i+1}
	movsd -24(%rax), %xmm6     # p_{i-1}
	movsd 144(%rax), %xmm7     # p_{i+2}
	movsd -80(%rax), %xmm8     # p_{i-2}
	movsd 8(%rax), %xmm9       # vx_i
	movsd 64(%rax), %xmm2      # vx_{i+1}
	movsd 40(%rax), %xmm15     # gamma_i

	# d = |p_{i+1} - p_{i-1}|
	subsd %xmm6, %xmm5           # xmm5 = p_{i+1} - p_{i-1}
	andpd %xmm3, %xmm5          # xmm5 = d

	# Save d in xmm14 (temporarily)
	movapd %xmm5, %xmm14        # xmm14 = d

	# diff2 = |p_{i+2} - p_{i-2}|
	subsd %xmm8, %xmm7           # xmm7 = p_{i+2} - p_{i-2}
	andpd %xmm3, %xmm7          # xmm7 = |diff2|

	# denom = max(diff2, 1e-99)
	maxsd %xmm10, %xmm7          # xmm7 = max(|diff2|, 1e-99)

	# b = d / denom
	movapd %xmm14, %xmm6         # xmm6 = d
	divsd %xmm7, %xmm6           # xmm6 = b

	# z = d / (gamma_i * p_i)
	mulsd %xmm4, %xmm15          # xmm15 = gamma_i * p_i
	movapd %xmm14, %xmm5         # xmm5 = d
	divsd %xmm15, %xmm5          # xmm5 = z

	# term1 = (0.85 - b) / 0.10
	movapd %xmm11, %xmm7         # xmm7 = 0.85
	subsd %xmm6, %xmm7           # xmm7 = 0.85 - b
	divsd %xmm12, %xmm7          # xmm7 = term1 = (0.85 - b) / 0.10

	# Clamp term1 to [0, 1]:
	# First max with 0
	maxsd %xmm1, %xmm7           # xmm7 = max(0, term1)
	# Then min with 1
	minsd %xmm0, %xmm7           # xmm7 = min(1, term1) -- clamped to [0,1]

	# term2 = (0.75 - z) / 0.50
	movapd %xmm13, %xmm8         # xmm8 = 0.75
	subsd %xmm5, %xmm8           # xmm8 = 0.75 - z
	divsd %xmm14, %xmm8          # Wait, xmm14 is d. I need 0.50.
	# Fix: I overwrote xmm14 with d. Let me reload 0.50.
	# Actually, let me reload 0.50 into a temp register.
	movapd %xmm14, %xmm15        # save d in xmm15 for now (we don't need it anymore)
	# Reload 0.50
	mov $0x3FE0000000000000, %rax
	movq %rax, (%rsp)
	movq %rax, 8(%rsp)
	movapd (%rsp), %xmm14        # xmm14 = 0.50
	# Continue with term2
	divsd %xmm14, %xmm8          # xmm8 = term2 = (0.75 - z) / 0.50

	# Cap term2 at 1 (min with 1)
	minsd %xmm0, %xmm8           # xmm8 = min(1, term2)

	# result = max(term1, term2)
	maxsd %xmm8, %xmm7           # xmm7 = max(term1_clamped, term2_capped)

	# Cap result at 1
	minsd %xmm0, %xmm7           # xmm7 = min(1, result)

	# Check if vx_{i+1} < vx_i
	cmpltsd %xmm9, %xmm2         # xmm2 was vx_{i+1}, now it has the comparison result
	# cmpltsd src, dst: sets dst to 1.0 if dst < src, else 0.0
	# So: cmpltsd %xmm9, %xmm2 means: if vx_{i+1} < vx_i, xmm2 = 1.0, else xmm2 = 0.0
	# But I need: if vx_{i+1} < vx_i, use xmm7; else use 1.0
	# So I can: result = xmm2 * xmm7 + (1 - xmm2) * 1.0
	# Or: result = xmm2 * xmm7 + (1.0 - xmm2)
	# Since 1.0 * (1.0 - xmm2) = 1.0 - xmm2

	# Actually, simpler: if xmm2 == 1.0 (vx_{i+1} < vx_i), flat[i] = xmm7
	# If xmm2 == 0.0 (vx_{i+1} >= vx_i), flat[i] = 1.0
	# We can do: flat[i] = xmm2 * xmm7 + (1.0 - xmm2) * 1.0
	# = xmm2 * xmm7 + 1.0 - xmm2

	# Let's compute: 1.0 - xmm2
	movapd %xmm0, %xmm5
	subsd %xmm2, %xmm5           # xmm5 = 1.0 - xmm2

	# xmm2 * xmm7
	mulsd %xmm7, %xmm2           # xmm2 = xmm2 * xmm7

	# Add them: xmm2 + xmm5
	addsd %xmm5, %xmm2           # xmm2 = final result

	# Store to flat[i]
	# flat[i] is at r13 + 8*i
	mov %r14, %rax
	shl $3, %rax
	lea (%r13, %rax), %rax
	movsd %xmm2, (%rax)

	# Increment i
	add $1, %r14
	jmp .Lloop_start

.Lloop_end:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size ni_flattening, .-ni_flattening
	.section .note.GNU-stack,"",@progbits
