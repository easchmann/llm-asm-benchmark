	.text
	.globl ni_flattening
	.type ni_flattening, @function

	# Constants
	.section .rodata
	.align 8
.Lone_d:
	.long 1
	.align 8
	.Leps_d:
	.long 99
	.align 8
	.Lneg_inf:
	.long 0xff80000000000000

	# double constants
	.align 8
	.Lone_f:
	.quad 1.0
	.align 8
	.Lzero_f:
	.quad 0.0
	.align 8
	.Leps:
	.quad 1e-99
	.align 8
	.Lneg_85_10:
	.quad -0.85  # we compute (0.85-b)/0.10 = 8.5 - 10*b
	.align 8
	.Lten:
	.quad 10.0
	.align 8
	.Leightfive:
	.quad 8.5
	.align 8
	.Lneg_75_50:
	.quad -0.75
	.align 8
	.Lhalf:
	.quad 0.5
	.align 8
	.Lfiveteen:
	.quad 15.0
	.align 8
	.Lneg_inf:
	.quad -inf
	.align 8
	.Linf:
	.quad inf

	.text
ni_flattening:
	# System V: rdi = n, rsi = q, rdx = flat
	movq %rdi, %r8      # r8 = n
	movq %rsi, %r9      # r9 = q
	movq %rdx, %r10     # r10 = flat

	# Preload constants
	movsd .Lone_f(%rip), %xmm1       # 1.0
	movsd .Lzero_f(%rip), %xmm2      # 0.0
	movsd .Leps(%rip), %xmm3         # 1e-99
	movsd .Lten(%rip), %xmm4         # 10.0
	movsd .Leightfive(%rip), %xmm5   # 8.5
	movsd .Lfiveteen(%rip), %xmm6    # 15.0

	movq $0, %rax                # i = 0

	# Loop condition: rax < r8
.Lloop_test:
	cmpq %r8, %rax
	jge .Lloop_end

	# i is in rax
	# Compute base indices for q:
	# q index for cell c, field v: 7*(c+2)+v
	# For cell i-2: c = rax-2, so c+2 = rax
	#   pressure at i-2: q[7*rax + 4]
	# For cell i-1: c = rax-1, c+2 = rax+1
	#   pressure at i-1: q[7*(rax+1) + 4]
	# For cell i: c = rax, c+2 = rax+2
	#   pressure at i: q[7*(rax+2) + 4]
	#   gamma at i: q[7*(rax+2) + 5]
	#   x-velocity at i: q[7*(rax+2) + 1]
	# For cell i+1: c = rax+1, c+2 = rax+3
	#   pressure at i+1: q[7*(rax+3) + 4]
	#   x-velocity at i+1: q[7*(rax+3) + 1]
	# For cell i+2: c = rax+2, c+2 = rax+4
	#   pressure at i+2: q[7*(rax+4) + 4]

	# Compute offsets
	# offset for cell i-2, field 4: 7*rax + 4
	# offset for cell i-1, field 4: 7*(rax+1) + 4 = 7*rax + 11
	# offset for cell i, field 4: 7*(rax+2) + 4 = 7*rax + 18
	# offset for cell i, field 5: 7*(rax+2) + 5 = 7*rax + 19
	# offset for cell i, field 1: 7*(rax+2) + 1 = 7*rax + 15
	# offset for cell i+1, field 4: 7*(rax+3) + 4 = 7*rax + 25
	# offset for cell i+1, field 1: 7*(rax+3) + 1 = 7*rax + 22
	# offset for cell i+2, field 4: 7*(rax+4) + 4 = 7*rax + 32

	# Load pressures
	# We need: p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
	# and: gamma_i, vx_i, vx_{i+1}

	# Use rax to compute base offset: 7*rax
	# Store 7*rax in a register

	movq %rax, %rcx
	imulq $7, %rcx            # rcx = 7*rax (in bytes? no, in double units, need *8)
	# Actually offsets are in bytes: each double is 8 bytes
	# So byte offset = 8 * (7*(c+2)+v)
	# Let me recompute:
	# cell i-2, field 4: double index = 7*rax + 4, byte offset = 8*(7*rax+4) = 56*rax + 32
	# cell i-1, field 4: double index = 7*rax + 11, byte offset = 8*(7*rax+11) = 56*rax + 88
	# cell i, field 4: double index = 7*rax + 18, byte offset = 8*(7*rax+18) = 56*rax + 144
	# cell i, field 5: double index = 7*rax + 19, byte offset = 8*(7*rax+19) = 56*rax + 152
	# cell i, field 1: double index = 7*rax + 15, byte offset = 8*(7*rax+15) = 56*rax + 120
	# cell i+1, field 4: double index = 7*rax + 25, byte offset = 8*(7*rax+25) = 56*rax + 200
	# cell i+1, field 1: double index = 7*rax + 22, byte offset = 8*(7*rax+22) = 56*rax + 176
	# cell i+2, field 4: double index = 7*rax + 32, byte offset = 8*(7*rax+32) = 56*rax + 256

	# Let's use: base = r9 + 56*rax
	movq %rax, %rcx
	leaq (%rcx,%rcx,2), %rcx    # rcx = 3*rax
	imulq $18, %rcx             # rcx = 54*rax ... hmm this is getting complex
	# Actually: 56*rax. Let me just compute it directly.
	movq %rax, %rcx
	leaq (%rcx,%rcx,2), %rcx    # rcx = 3*rax
	imulq $18, %rcx             # rcx = 54*rax
	# Not clean. Let me use a different approach.
	# 56 = 32 + 16 + 8 = 56. Or just use imul with immediate.
	# Actually x86-64 allows 32-bit signed immediate in imul reg, imm32.
	# 56 fits in 32 bits.
	movq %rax, %rcx
	imulq $56, %rcx             # rcx = 56*rax (byte offset from q base for field 0 of cell i-2... wait)
	# No: byte offset for double index d is 8*d.
	# double index for cell i-2, field 4 is 7*rax + 4
	# byte offset = 8*(7*rax+4) = 56*rax + 32
	# So if I compute 56*rax, then add 32 for p_{i-2}, etc.
	# Good. rcx = 56*rax

	# Load values
	movsd 32(%r9,%rcx), %xmm0   # p_{i-2}
	movsd 88(%r9,%rcx), %xmm7   # p_{i-1}
	movsd 144(%r9,%rcx), %xmm8  # p_i
	movsd 152(%r9,%rcx), %xmm9  # gamma_i
	movsd 120(%r9,%rcx), %xmm10 # vx_i
	movsd 200(%r9,%rcx), %xmm11 # p_{i+1}
	movsd 176(%r9,%rcx), %xmm12 # vx_{i+1}
	movsd 256(%r9,%rcx), %xmm13 # p_{i+2}

	# d = |p_{i+1} - p_{i-1}|
	# We need to compute abs(p_{i+1} - p_{i-1})
	movsd %xmm11, %xmm14
	subsd %xmm7, %xmm14          # xmm14 = p_{i+1} - p_{i-1}
	# Take absolute value: and with sign mask
	# For double, sign bit is bit 63
	movsd .Leps(%rip), %xmm15
	movsd %xmm14, %xmm15
	andpd %xmm15, %xmm15        # This won't work correctly for abs
	# Better: use a constant mask for absolute value of double
	# The mask for |double| is 0x7FFFFFFFFFFFFFFF
	# Let me define it

	.section .rodata
	.align 8
	.Labs_mask:
	.quad 0x7FFFFFFFFFFFFFFF

	.text
	movsd .Labs_mask(%rip), %xmm14
	andpd %xmm14, %xmm14        # xmm14 = |p_{i+1} - p_{i-1}| = d

	# denom = max(|p_{i+2} - p_{i-2}|, 1e-99)
	movsd %xmm13, %xmm15
	subsd %xmm0, %xmm15          # xmm15 = p_{i+2} - p_{i-2}
	# Take abs
	movsd .Labs_mask(%rip), %xmm16
	andpd %xmm15, %xmm16        # Hmm, need to be careful with registers
	# Let me redo this more carefully with register management

	# Let me restart the register allocation more carefully.
	# I'll use xmm0-xmm15 carefully.

	# Let me redo the computation part.

	# Actually, let me restructure. I'll recompute using a cleaner register scheme.

	# First, let me finish loading all needed values and then compute.

	# Let me start over with the computation after loading:
	# xmm0 = p_{i-2}
	# xmm7 = p_{i-1}
	# xmm8 = p_i
	# xmm9 = gamma_i
	# xmm10 = vx_i
	# xmm11 = p_{i+1}
	# xmm12 = vx_{i+1}
	# xmm13 = p_{i+2}

	# Compute d = |p_{i+1} - p_{i-1}|
	movsd %xmm11, %xmm14
	subsd %xmm7, %xmm14
	movsd .Labs_mask(%rip), %xmm15
	andpd %xmm14, %xmm15        # xmm15 = d

	# Compute denom_raw = |p_{i+2} - p_{i-2}|
	movsd %xmm13, %xmm14
	subsd %xmm0, %xmm14
	andpd %xmm14, %xmm14        # xmm14 = |p_{i+2} - p_{i-2}|
	
	# denom = max(xmm14, eps)
	movsd .Leps(%rip), %xmm16
	comisd %xmm16, %xmm14       # compare xmm14 with eps
	jb .Ldenom_is_eps           # if xmm14 < eps, use eps
	movsd %xmm14, %xmm16        # else use xmm14
	jmp .Ldenom_done
.Ldenom_is_eps:
	# xmm16 already has eps
.Ldenom_done:
	# xmm16 = denom

	# b = d / denom = xmm15 / xmm16
	divsd %xmm16, %xmm15        # xmm15 = b

	# z = d / (gamma * p_i) = d / (gamma_i * p_i)
	# First compute gamma_i * p_i
	movsd %xmm9, %xmm14
	mulsd %xmm8, %xmm14         # xmm14 = gamma_i * p_i

	# z = d / (gamma_i * p_i)
	movsd %xmm15, %xmm16        # Wait, xmm15 is now b. I need d again.
	# I need to save d or recompute. Let me restructure.

	# This is getting messy. Let me use a cleaner approach.

	# Restart computation with better register management:

	# After loading:
	# xmm0 = p_{i-2}
	# xmm7 = p_{i-1}  
	# xmm8 = p_i
	# xmm9 = gamma_i
	# xmm10 = vx_i
	# xmm11 = p_{i+1}
	# xmm12 = vx_{i+1}
	# xmm13 = p_{i+2}

	# Step 1: Compute d = |p_{i+1} - p_{i-1}|
	movsd %xmm11, %xmm14        # xmm14 = p_{i+1}
	subsd %xmm7, %xmm14         # xmm14 = p_{i+1} - p_{i-1}
	movsd .Labs_mask(%rip), %xmm15
	andpd %xmm14, %xmm15        # xmm15 = d

	# Save d in a memory location or in another register.
	# Let's keep d in xmm15 for now, but I'll need it again.
	# I'll compute b first, then recompute or save d.

	# Step 2: Compute denom = max(|p_{i+2} - p_{i-2}|, 1e-99)
	movsd %xmm13, %xmm14        # xmm14 = p_{i+2}
	subsd %xmm0, %xmm14         # xmm14 = p_{i+2} - p_{i-2}
	andpd %xmm14, %xmm14        # xmm14 = |p_{i+2} - p_{i-2}|
	
	movsd .Leps(%rip), %xmm16
	comisd %xmm16, %xmm14
	jb .Luse_eps
	movsd %xmm14, %xmm16
.Luse_eps:
	# xmm16 = denom

	# Step 3: b = d / denom
	movsd %xmm15, %xmm14        # xmm14 = d (saved)
	divsd %xmm16, %xmm14        # xmm14 = b

	# Step 4: z = d / (gamma_i * p_i)
	# Need d again. xmm15 still has d.
	movsd %xmm9, %xmm16         # xmm16 = gamma_i
	mulsd %xmm8, %xmm16         # xmm16 = gamma_i * p_i
	movsd %xmm15, %xmm15        # d is still in xmm15
	divsd %xmm16, %xmm15        # xmm15 = z

	# Now: xmm14 = b, xmm15 = z

	# Step 5: Check if vx_{i+1} < vx_i
	comisd %xmm10, %xmm12       # compare vx_{i+1} with vx_i
	jae .Lvx_not_less           # if vx_{i+1} >= vx_i, flat[i] = 1.0

	# vx_{i+1} < vx_i, so compute the flattening coefficient

	# val1 = (0.85 - b) / 0.10 = 8.5 - 10*b
	# First: 10 * b
	movsd %xmm14, %xmm16        # xmm16 = b
	movsd .Lten(%rip), %xmm17
	mulsd %xmm16, %xmm17        # xmm17 = 10*b

	# 8.5 - 10*b
	movsd .Leightfive(%rip), %xmm16
	subsd %xmm17, %xmm16        # xmm16 = 8.5 - 10*b

	# Clamp to [0, 1]
	# If xmm16 < 0, set to 0. If xmm16 > 1, set to 1.
	comisd .Lzero_f(%rip), %xmm16
	jb .Lval1_below_zero
	comisd .Lone_f(%rip), %xmm16
	jbe .Lval1_ok
	movsd .Lone_f(%rip), %xmm16  # cap at 1
	jmp .Lval1_done
.Lval1_below_zero:
	movsd .Lzero_f(%rip), %xmm16  # floor at 0
.Lval1_ok:
.Lval1_done:
	# xmm16 = clamped val1

	# val2 = (0.75 - z) / 0.50 = 1.5 - 2*z
	# First: 2 * z
	movsd %xmm15, %xmm17        # xmm17 = z
	movsd .Lzero_f(%rip), %xmm18
	# 2.0 = 1.0 + 1.0, or use a constant
	# Let me define 2.0
	.section .rodata
	.align 8
	.Ltwo:
	.quad 2.0
	.align 8
	.Lone_point_five:
	.quad 1.5
	.text

	movsd .Ltwo(%rip), %xmm18
	mulsd %xmm17, %xmm18        # xmm18 = 2*z

	# 1.5 - 2*z
	movsd .Lone_point_five(%rip), %xmm17
	subsd %xmm18, %xmm17        # xmm17 = 1.5 - 2*z

	# Cap at 1 (but don't floor at 0, as per "capped at 1")
	comisd .Lone_f(%rip), %xmm17
	jbe .Lval2_ok
	movsd .Lone_f(%rip), %xmm17
.Lval2_ok:
	# xmm17 = capped val2

	# result = max(val1, val2), then cap at 1
	# val1 is already in [0,1], val2 is capped at 1 but could be negative
	comisd %xmm17, %xmm16       # compare val1 with val2
	jbe .Luse_val2              # if val1 <= val2, use val2
	# else use val1 (xmm16)
	jmp .Lresult_clamped
.Luse_val2:
	movsd %xmm17, %xmm16        # xmm16 = val2
.Lresult_clamped:
	# xmm16 = max(val1, val2)
	# Cap at 1
	comisd .Lone_f(%rip), %xmm16
	jbe .Lstore_result
	movsd .Lone_f(%rip), %xmm16
.Lstore_result:
	# Store to flat[i]
	movq %rax, %rcx
	leaq (%r10,%rcx,8), %rcx
	movsd %xmm16, (%rcx)

	jmp .Lnext_iter

.Lvx_not_less:
	# flat[i] = 1.0
	movsd .Lone_f(%rip), %xmm16
	movq %rax, %rcx
	leaq (%r10,%rcx,8), %rcx
	movsd %xmm16, (%rcx)

.Lnext_iter:
	incq %rax
	jmp .Lloop_test

.Lloop_end:
	ret

	.size ni_flattening, .-ni_flattening
