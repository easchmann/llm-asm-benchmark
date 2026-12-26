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

	# Save d in xmm14 (temporarily) - wait, I should use a different register
	# Let me use xmm14 carefully. Actually, let me re-plan register usage.
	
	# Let me reload 0.50 into xmm14 later when needed. For now, keep d in xmm5.
	
	# diff2 = |p_{i+2} - p_{i-2}|
	subsd %xmm8, %xmm7           # xmm7 = p_{i+2} - p_{i-2}
	andpd %xmm3, %xmm7          # xmm7 = |diff2|

	# denom = max(diff2, 1e-99)
	maxsd %xmm10, %xmm7          # xmm7 = max(|diff2|, 1e-99)

	# b = d / denom
	divsd %xmm7, %xmm5           # xmm5 = b

	# z = d / (gamma_i * p_i)
	# We need d again. Let me reload or save it.
	# Actually, I can recompute or save. Let me save d in a new location.
	# Let me recompute d or use a different approach.
	
	# Let me restructure: I'll compute z first using a saved copy of d.
	# But I already used xmm5 for b. Let me save d before computing b.
	
	# Actually, let me redo this more carefully. I'll reload the pressures if needed.
	# Or better: save d in a memory location or use another register.
	
	# Let me use the following strategy:
	# 1. Compute d and save it.
	# 2. Compute b using d.
	# 3. Compute z using d.
	
	# Since I already computed b in xmm5, let me recompute d or use the fact that 
	# I can reload p_{i+1} and p_{i-1}. But that's inefficient.
	
	# Alternative: Let me just recompute d from the already loaded values.
	# I still have p_{i+1} in... no, I overwrote xmm5. 
	# Let me reload p_{i+1} and p_{i-1} to recompute d, or better, let me save d.
	
	# Let me restart with better register management.
	# I'll use:
	# xmm4 = p_i
	# xmm15 = gamma_i
	# xmm9 = vx_i
	# xmm2 = vx_{i+1}
	# And for the pressure differences, I'll compute d and keep it.
	
	# Actually, the cleanest approach: reload what I need.
	
	# Recompute d:
	movsd 88(%rax), %xmm6       # reload p_{i+1}
	movsd -24(%rax), %xmm7      # reload p_{i-1}
	subsd %xmm7, %xmm6          # p_{i+1} - p_{i-1}
	andpd %xmm3, %xmm6          # d in xmm6
	
	# Now xmm6 = d, xmm5 = b
	# Compute z = d / (gamma_i * p_i)
	mulsd %xmm4, %xmm15         # xmm15 = gamma_i * p_i
	divsd %xmm15, %xmm6         # wait, this gives d/(gamma*p), but I need to keep d for potential reuse
	# Actually, I need d for both b and z. Let me save d.
	
	# Let me save d in a temporary spot. I'll use xmm14 (which currently has 0.50).
	# I'll reload 0.50 later.
	
	# Let me redo this more carefully from the start with proper register management.
	
	# Scratch: I'll use xmm5, xmm6, xmm7, xmm8 for intermediate calculations
	# Keep: xmm0=1.0, xmm1=0.0, xmm2=vx_{i+1}, xmm3=abs_mask, xmm4=p_i, 
	#       xmm9=vx_i, xmm10=1e-99, xmm11=0.85, xmm12=0.10, xmm13=0.75, xmm14=0.50, xmm15=gamma_i
	
	# Recompute d:
	movsd 88(%rax), %xmm6       # p_{i+1}
	movsd -24(%rax), %xmm7      # p_{i-1}
	subsd %xmm7, %xmm6          # p_{i+1} - p_{i-1}
	andpd %xmm3, %xmm6          # xmm6 = d
	
	# Save d in xmm5 (overwriting b which we haven't computed yet properly)
	# Actually, let me compute b and z properly.
	
	# d is in xmm6. Let me copy it for z computation.
	movapd %xmm6, %xmm5        # xmm5 = d (for z)
	
	# Compute b:
	# diff2 = |p_{i+2} - p_{i-2}|
	movsd 144(%rax), %xmm7     # p_{i+2}
	movsd -80(%rax), %xmm8     # p_{i-2}
	subsd %xmm8, %xmm7          # p_{i+2} - p_{i-2}
	andpd %xmm3, %xmm7          # xmm7 = |diff2|
	maxsd %xmm10, %xmm7         # xmm7 = max(|diff2|, 1e-99)
	divsd %xmm7, %xmm6          # xmm6 = b = d / max(|diff2|, 1e-99)
	
	# Compute z = d / (gamma_i * p_i)
	mulsd %xmm4, %xmm15         # xmm15 = gamma_i * p_i
	divsd %xmm15, %xmm5         # xmm5 = z = d / (gamma_i * p_i)
	
	# Now: xmm5 = z, xmm6 = b
	# term1 = (0.85 - b) / 0.10, clamped to [0, 1]
	movapd %xmm11, %xmm7        # xmm7 = 0.85
	subsd %xmm6, %xmm7          # xmm7 = 0.85 - b
	divsd %xmm12, %xmm7         # xmm7 = (0.85 - b) / 0.10
	maxsd %xmm1, %xmm7          # xmm7 = max(0, term1)
	minsd %xmm0, %xmm7          # xmm7 = min(1, term1) = clamped term1
	
	# term2 = (0.75 - z) / 0.50, capped at 1
	movapd %xmm13, %xmm8        # xmm8 = 0.75
	subsd %xmm5, %xmm8          # xmm8 = 0.75 - z
	divsd %xmm14, %xmm8         # xmm8 = (0.75 - z) / 0.50
	minsd %xmm0, %xmm8          # xmm8 = min(1, term2) = capped term2
	
	# result = max(term1_clamped, term2_capped)
	maxsd %xmm8, %xmm7          # xmm7 = max(term1, term2)
	minsd %xmm0, %xmm7          # xmm7 = min(1, result) = final computed value
	
	# Check if vx_{i+1} < vx_i
	# If true, flat[i] = xmm7; else flat[i] = 1.0
	cmpltsd %xmm9, %xmm2        # xmm2 = 1.0 if vx_{i+1} < vx_i, else 0.0
	
	# flat[i] = xmm2 * xmm7 + (1.0 - xmm2) * 1.0
	# = xmm2 * xmm7 + 1.0 - xmm2
	
	# Compute 1.0 - xmm2
	movapd %xmm0, %xmm5         # xmm5 = 1.0
	subsd %xmm2, %xmm5          # xmm5 = 1.0 - xmm2
	
	# Compute xmm2 * xmm7
	mulsd %xmm7, %xmm2          # xmm2 = xmm2 * xmm7
	
	# Add
	addsd %xmm5, %xmm2          # xmm2 = final result
	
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
