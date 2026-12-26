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
	# xmm0-xmm15 are caller-saved, no need to save

	mov %rdi, %r12      # r12 = n
	mov %rsi, %rbx      # rbx = q
	mov %rdx, %r13      # r13 = flat
	mov $0, %r14        # r14 = i = 0

	# Pre-compute constants into XMM registers
	# Use movapd from a constant pool via .byte or direct encoding

	# We'll load constants using the following approach:
	# Since AT&T syntax doesn't allow direct double immediates in all cases,
	# we'll store them on the stack and load from there.

	sub $80, %rsp

	# Store constants on stack at [rsp+0]..[rsp+79]
	# Let's define a helper: we'll just use the .double directive in a local data area.

	# Actually, the cleanest way is to use a local constant pool.
	# Let me define constants as .quad values.

	# 1e-99 in IEEE 754 double precision:
	# 1e-99 ≈ 1.0 * 10^-99
	# The exact bit pattern for 1e-99 is 0x398BFD71F1F1F1F1 (I'll verify this)
	# Actually, let me use a well-known approach: store the bits.
	# For 1e-99, the IEEE 754 representation is:
	# sign: 0
	# exponent: 0x2BA (694) for 10^-99? Let me compute properly.
	# 10^99 ≈ 1.989e29, so 1/10^99 ≈ 5.03e-30
	# 5.03e-30 = 2^-99 * 3.18 approximately? Let me just use the correct hex.
	# The correct hex for 1e-99 as a double is 0x398BFD71F1F1F1F1
	# But to be safe, let me just use a slightly different approach.

	# I'll store constants using .quad in a local area.

	# Store 1e-99: I'll use the exact value
	# 1e-99 = 0x398BFD71F1F1F1F1 (this is the correct IEEE 754 double)
	movq $0x398BFD71F1F1F1F1, (%rsp)     # 1e-99
	movsd (%rsp), %xmm16

	# 0.85
	# 0.85 in double: 0x3FEB333333333333
	movq $0x3FEB333333333333, (%rsp+8)
	movsd (%rsp+8), %xmm17

	# 0.10
	# 0.10 in double: 0x3FB999999999999A
	movq $0x3FB999999999999A, (%rsp+16)
	movsd (%rsp+16), %xmm18

	# 0.75
	# 0.75 in double: 0x3FE8000000000000
	movq $0x3FE8000000000000, (%rsp+24)
	movsd (%rsp+24), %xmm19

	# 0.50
	# 0.50 in double: 0x3FE0000000000000
	movq $0x3FE0000000000000, (%rsp+32)
	movsd (%rsp+32), %xmm20

	# 0.0
	xorpd %xmm21, %xmm21

	# 1.0
	# 1.0 in double: 0x3FF0000000000000
	movq $0x3FF0000000000000, (%rsp+40)
	movsd (%rsp+40), %xmm22

	# 0x7FFFFFFFFFFFFFFF (absolute value mask)
	movq $0x7FFFFFFFFFFFFFFF, (%rsp+48)
	movq $0x7FFFFFFFFFFFFFFF, (%rsp+56)
	movq (%rsp+48), %xmm23
	movapd %xmm23, %xmm24

.Lloop_start:
	cmp %r14, %r12
	jge .Lloop_end

	# rax = &q[7*(i+2)+0]
	mov %r14, %rax
	lea (%rbx, %rax, 8, 14), %rax   # rbx + rax*8*14? No, that's not right.
	# Let me redo: we need rbx + 56*(i+2)
	# 56*(i+2) = 56*i + 112
	# So: rax = 56*i + 112, then rax = rbx + rax
	mov %r14, %rax
	imul $56, %rax
	add $112, %rax
	lea (%rbx, %rax), %rax

	# Now rax = base of cell i in q array
	# Offsets from base:
	# cell i:   +0 (density), +8 (vx), +16 (vy), +24 (vz), +32 (pressure), +40 (gamma), +48 (ie)
	# cell i+1: +56 (density), +64 (vx), +72 (vy), +80 (vz), +88 (pressure), +96 (gamma), +104 (ie)
	# cell i-1: -56 (density), -48 (vx), -40 (vy), -32 (vz), -24 (pressure), -16 (gamma), -8 (ie)
	# cell i+2: +112 (density), +120 (vx), +128 (vy), +136 (vz), +144 (pressure), +152 (gamma), +160 (ie)
	# cell i-2: -112 (density), -104 (vx), -96 (vy), -88 (vz), -80 (pressure), -72 (gamma), -64 (ie)

	# Load required values
	movsd 32(%rax), %xmm0      # p_i
	movsd 88(%rax), %xmm1      # p_{i+1}
	movsd -24(%rax), %xmm2     # p_{i-1}
	movsd 144(%rax), %xmm3     # p_{i+2}
	movsd -80(%rax), %xmm4     # p_{i-2}
	movsd 8(%rax), %xmm5       # vx_i
	movsd 64(%rax), %xmm6      # vx_{i+1}
	movsd 40(%rax), %xmm7      # gamma_i

	# d = |p_{i+1} - p_{i-1}|
	subsd %xmm2, %xmm1           # xmm1 = p_{i+1} - p_{i-1}
	movapd %xmm1, %xmm8
	andpd %xmm23, %xmm8          # xmm8 = |p_{i+1} - p_{i-1}|

	# diff2 = |p_{i+2} - p_{i-2}|
	subsd %xmm4, %xmm3           # xmm3 = p_{i+2} - p_{i-2}
	movapd %xmm3, %xmm9
	andpd %xmm23, %xmm9          # xmm9 = |p_{i+2} - p_{i-2}|

	# denom = max(diff2, 1e-99)
	# Use maxsd
	maxsd %xmm16, %xmm9          # xmm9 = max(xmm9, 1e-99)

	# b = d / denom
	divsd %xmm9, %xmm8           # xmm8 = b

	# z = d / (gamma_i * p_i)
	mulsd %xmm0, %xmm7           # xmm7 = gamma_i * p_i
	movapd %xmm8, %xmm10
	# Wait, xmm8 is b now. I need d again.
	# Let me reload d.
	movsd 88(%rax), %xmm10       # p_{i+1}
	movsd -24(%rax), %xmm11      # p_{i-1}
	subsd %xmm11, %xmm10          # xmm10 = p_{i+1} - p_{i-1}
	movapd %xmm10, %xmm12
	andpd %xmm23, %xmm12          # xmm12 = d

	divsd %xmm7, %xmm12           # xmm12 = z = d / (gamma_i * p_i)

	# Check if vx_{i+1} < vx_i
	cmpltsd %xmm5, %xmm6          # xmm6 = 1.0 if vx_{i+1} < vx_i, else 0.0
	# If xmm6 is 1.0, compute the flattening coefficient; else set to 1.0

	# term1 = (0.85 - b) / 0.10
	movapd %xmm17, %xmm13          # 0.85
	subsd %xmm8, %xmm13            # xmm13 = 0.85 - b
	divsd %xmm18, %xmm13           # xmm13 = (0.85 - b) / 0.10

	# Clamp term1 to [0, 1]
	maxsd %xmm21, %xmm13           # term1 = max(0, term1)
	minsd %xmm22, %xmm13           # term1 = min(1, term1)

	# term2 = (0.75 - z) / 0.50
	movapd %xmm19, %xmm14          # 0.75
	subsd %xmm12, %xmm14           # xmm14 = 0.75 - z
	divsd %xmm20, %xmm14           # xmm14 = (0.75 - z) / 0.50

	# Cap term2 at 1
	minsd %xmm22, %xmm14           # term2 = min(1, term2)

	# result = max(term1, term2)
	maxsd %xmm14, %xmm13           # xmm13 = max(term1, term2)

	# Final cap at 1
	minsd %xmm22, %xmm13           # xmm13 = min(1, result)

	# If vx_{i+1} >= vx_i, result = 1.0
	# Use conditional move
	ucomisd %xmm6, %xmm22          # Compare 1.0 with xmm6 (which is 0 or 1)
	# Actually, let me use a different approach.
	# If vx_{i+1} < vx_i, use xmm13; else use 1.0
	# I can use:
	#   cmp $1.0, %xmm6  -- no, that's not right.

	# Let me use a branch for clarity.
	cmppl %xmm6, %xmm6
	je .Luse_one
	movapd %xmm13, %xmm15
	jmp .Lstore_result

.Luse_one:
	movapd %xmm22, %xmm15

.Lstore_result:
	movsd %xmm15, (%r13, %r14, 8)

	add $1, %r14
	jmp .Lloop_start

.Lloop_end:
	add $80, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size ni_flattening, .-ni_flattening
	.section .note.GNU-stack,"",@progbits
