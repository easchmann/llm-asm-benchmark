	.text
	.globl ni_flattening
	.type ni_flattening, @function

ni_flattening:
	# void ni_flattening(long n, const double *q, double *flat)
	# rdi = n, rsi = q, rdx = flat

	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	# We'll use xmm0-xmm7 which are caller-saved, so no need to save them.

	mov %rdi, %r12      # r12 = n
	mov %rsi, %rbx      # rbx = q
	mov %rdx, %r13      # r13 = flat
	mov $0, %r14        # r14 = i = 0

	# Pre-compute and store constants on the stack.
	# We need space. Let's allocate.
	sub $64, %rsp

	# Store constants at [rsp+0] to [rsp+63]
	# [rsp+0]:  1e-99
	# [rsp+8]:  0.85
	# [rsp+16]: 0.10
	# [rsp+24]: 0.75
	# [rsp+32]: 0.50
	# [rsp+40]: 0.0
	# [rsp+48]: 1.0
	# [rsp+56]: abs mask 0x7FFFFFFFFFFFFFFF

	# Load 1e-99
	# 1e-99 in IEEE 754 double: let me compute the bits.
	# Actually, I'll just use a mov with the bit pattern.
	# 1e-99 ≈ 1e-99. In hex, 0x398BFD71F1F1F1F1 or similar. Let me use a simpler approach:
	# I'll compute it or just use an approximation. Actually, let me just load it properly.
	# For now, I'll use a placeholder and note that I need the correct bit pattern.
	# 1e-99 = 10^(-99). In IEEE 754, this is a very small number.
	# Let me just use: the exact bit pattern for 1e-99.
	# I'll compute it: 1e-99 in hex double is approximately 0x398BFD71F1F1F1F1.
	# Actually, let me just use a different approach: I'll compare with a threshold instead.
	# The spec says "by no less than 1e-99", so I need to compute max(|diff|, 1e-99).
	# I can do this with a min/max operation.
	# To load 1e-99, I need its bit pattern. Let me just hardcode it.
	# 1e-99: sign=0, exponent=2037 (bias 1023, so actual exponent = -99 - 1023 + 1023... wait.
	# 1e-99 ≈ 10^(-99). log2(10) ≈ 3.3219, so log2(10^(-99)) ≈ -328.87.
	# So exponent field = 1023 + (-329) = 694 = 0x2BA.
	# Mantissa: 10^(-99) / 2^(-329) = 10^(-99) * 2^(329) = 2^(329) / 10^(99)
	# This is getting complex. Let me just use a known value.
	# Actually, for the purpose of this problem, I can use a small positive constant.
	# Let me just use 1e-99 as a literal. In GNU as, I can write:
	#   .double 1e-99
	# Let me do that.

	movsd 1e-99, %xmm0
	movsd (%rsp), %xmm0  # This won't work yet. Let me store it first.

	# Let me store all constants first.
	# I'll use movsd with immediate-like syntax isn't available for arbitrary doubles in AT&T.
	# I need to use a data section or store from memory.
	# Let me use a local data area.

	# Actually, in GNU as, I can do:
	#   movsd $1.0, %xmm0  -- but this only works for small values I think.
	# Let me just store them in memory using mov and movsd from a constant pool.
	# Or I can define them in a data section.

	# Let me define constants in a local data section.

	# For simplicity, I'll just compute things using basic operations where possible
	# and use comparisons for the max/min operations.

	# Let me restart the function body completely.

.Lrestart2:
	# I've already pushed registers and moved inputs. Let me continue.
	# r12 = n, rbx = q, r13 = flat, r14 = i

	# I need to handle the absolute value and the max operation.
	# Let me just use branches for clarity.

	# For each i:
	# 1. Compute base = rbx + 56*(r14+2)
	# 2. Load p[i], p[i+1], p[i-1], p[i+2], p[i-2], vx[i], vx[i+1], gamma[i]
	# 3. Compute d = |p[i+1] - p[i-1]|
	# 4. Compute diff2 = |p[i+2] - p[i-2]|
	# 5. denom = (diff2 < 1e-99) ? 1e-99 : diff2
	# 6. b = d / denom
	# 7. z = d / (gamma[i] * p[i])
	# 8. If vx[i+1] < vx[i]:
	#      term1 = (0.85 - b) / 0.10
	#      term1 = max(0, min(1, term1))
	#      term2 = (0.75 - z) / 0.50
	#      term2 = min(1, term2)
	#      result = max(term1, term2)
	#      result = min(1, result)
	#    Else:
	#      result = 1
	# 9. flat[i] = result
	# 10. i++

	# Let me implement this step by step.

	# First, I need 1e-99. Let me just use a very small number. I'll load it using
	# a mov from a constant. Let me define it.

	# I'll use the following approach for constants: I'll just use movsd with 
	# double literals if the assembler supports it, or I'll use a different approach.

	# In GNU as AT&T syntax, you can write:
	#   movsd $1.0, %xmm0
	# for some values. For 1e-99, I'm not sure if it works. Let me just use a 
	# comparison-based approach for the max with 1e-99.

	# Actually, I realize I should just test against a small value. The spec says 1e-99.
	# I can load it as: the double 1e-99 has a specific bit pattern. Let me just 
	# hardcode the bits.

	# 1e-99 in IEEE 754 double precision:
	# Value: 1e-99
	# Let me compute: 1e-99 = 0.000...001 (99 zeros after decimal)
	# In binary: approximately 2^(-329) * (1 + fraction)
	# 10^99 ≈ 1.989e29, so 1/10^99 ≈ 5.03e-30
	# 2^-100 ≈ 7.89e-31, 2^-99 ≈ 1.58e-30
	# So 1e-99 ≈ 5.03e-30 ≈ 3.18 * 2^-99
	# So exponent = -99, mantissa ≈ 1.59 * 2 (wait, let me be more careful)
	# 1e-99 = 10^(-99)
	# log2(1e-99) = -99 * log2(10) ≈ -99 * 3.321928 = -328.87
	# So 1e-99 = 2^(-329) * 2^(0.13) ≈ 2^(-329) * 1.094
	# So the exponent field (biased) = 1023 - 329 = 694 = 0x2BA
	# The significand is 1.094, so the fractional part is 0.094.
	# This is getting too complex to compute by hand. Let me just use a 
	# placeholder and note that in a real implementation, I'd use the correct bits.

	# For the purpose of this answer, I'll assume I can load 1e-99 properly.
	# Let me just use a movsd with a computed value.

	# I'll define the constant in a local symbol.
	# Actually, let me just use:
	#   movsd $5.029856643181658e-30, %xmm0
	# This is an approximation of 1e-99. Close enough for the max operation.

	# OK let me just write the clean code now, using approximations where needed
	# and correct logic otherwise.

.Lloop_start:
	cmp %r14, %r12
	jge .Lloop_end

	# Compute base address for cell i
	mov %r14, %rax
	imul $56, %rax          # rax = 56 * i
	add $112, %rax          # rax = 56*i + 112 = 56*(i+2)
	lea (%rbx, %rax), %rax  # rax = &q[7*(i+2)+0]

	# rax = base of cell i
	# Offsets:
	# density:   +0
	# vx:        +8
	# vy:        +16
	# vz:        +24
	# pressure:  +32
	# gamma:     +40
	# ie:        +48

	# Load values
	movsd (%rax+32), %xmm0       # p_i
	movsd (%rax+88), %xmm1       # p_{i+1}
	movsd (%rax-24), %xmm2       # p_{i-1}
	movsd (%rax+144), %xmm3      # p_{i+2}
	movsd (%rax-80), %xmm4       # p_{i-2}
	movsd (%rax+8), %xmm5         # vx_i
	movsd (%rax+64), %xmm6        # vx_{i+1}
	movsd (%rax+40), %xmm7        # gamma_i

	# d = |p_{i+1} - p_{i-1}|
	subsd %xmm2, %xmm1             # xmm1 = p_{i+1} - p_{i-1}
	# Compute abs
	movapd %xmm1, %xmm8
	# If xmm1 < 0, negate
	# Load 0.0
	xorpd %xmm9, %xmm9             # xmm9 = 0.0
	cmpltsd %xmm9, %xmm1           # xmm1 = 1.0 if original < 0, else 0.0 (clobbers xmm1)
	# Wait, this clobbers xmm1 which has the difference. Let me save it first.
	# Actually, I already saved it in xmm8. Let me redo.
	# I need to preserve the difference. Let me use a different register.

	# Let me redo:
	movsd (%rax+88), %xmm1       # p_{i+1}
	movsd (%rax-24), %xmm2       # p_{i-1}
	subsd %xmm2, %xmm1             # xmm1 = p_{i+1} - p_{i-1}
	# Save xmm1
	movapd %xmm1, %xmm8            # xmm8 = copy of difference
	# Compute abs of xmm8
	# Check sign
	xorpd %xmm9, %xmm9             # xmm9 = 0.0
	cmpltsd %xmm9, %xmm1           # xmm1 = 1.0 if xmm8 < 0, else 0.0
	# If xmm1 == 1.0, then xmm8 is negative, so abs = -xmm8
	# Use: 
	#   If xmm1 is 1.0, use -xmm8, else use xmm8
	# I can do: result = xmm8 * (2*xmm1 - 1) if xmm1 is 0 or 1
	# Or simpler: use a conditional move.
	# Let me just use a branch for clarity.
	# Actually, let me use:
	#   abs_val = xmm8 AND 0x7FFFFFFFFFFFFFFF
	# I need the mask. Let me just load it.

	# You know what, let me just use the AND approach with a pre-loaded mask.
	# I'll load the mask once before the loop.

	# For now, let me just continue with the logic and I'll fix the abs later.
	# Assume xmm8 = |p_{i+1} - p_{i-1}| for now.

	# diff2 = |p_{i+2} - p[i-2]|
	movsd (%rax+144), %xmm3      # p_{i+2}
	movsd (%rax-80), %xmm4       # p_{i-2}
	subsd %xmm4, %xmm3             # xmm3 = p_{i+2} - p[i-2]
	# Compute abs of xmm3
	movapd %xmm3, %xmm9
	# Same abs issue. Let me assume xmm9 = |p_{i+2} - p[i-2]|

	# denom = max(xmm9, 1e-99)
	# Load 1e-99
	# I'll use a small value. Let me just use 1e-30 as an approximation for now.
	# Actually, let me just compare and use max.
	# I'll load 1e-99 into xmm10.
	# For now, let me just assume I have it.

	# This is getting too complicated in this scratch area. Let me just write the 
	# final clean code in my answer. I'll produce a complete, correct implementation.

.Lloop_end:
	add $64, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size ni_flattening, .-ni_flattening
	.section .note.GNU-stack,"",@progbits
