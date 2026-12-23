	.file	"spark_flattening.s"
	.text
	.globl spark_flattening
	.type spark_flattening, @function

# System V x86-64: rdi=n, rsi=q, rdx=flat

# Constants (loaded via movsd from rodata or immediate)
	.p2align 4
	.section .rodata
.Lconst_0p85:
	.longlong 0.85
.Lconst_0p75:
	.longlong 0.75
.Lconst_0p25:
	.longlong 0.25
.Lconst_1p0:
	.longlong 1.0
.Lconst_0p0:
	.longlong 0.0
.Lconst_1e99:
	.longlong 1e-99
.Lconst_1p0d:
	.longlong 1.0

# Pre-computed constants:
# denom1 = 0.85 - 0.75 = 0.10
# denom2 = 0.75 - 0.25 = 0.50
.Lconst_0p10:
	.longlong 0.10
.Lconst_0p50:
	.longlong 0.50

	.text
spark_flattening:
	push	rbp
	mov	rbp, rsp
	push	r12
	push	r13
	push	r14
	push	r15
	# rdi = n, rsi = q, rdx = flat
	mov	r12, rdi		# n
	mov	r13, rsi		# q pointer
	mov	r14, rdx		# flat pointer

	# Load constants
	movsd	.Lconst_0p10(%rip), %xmm0		# 0.10
	movupd	%xmm0, %xmm1
	movsd	.Lconst_0p50(%rip), %xmm2		# 0.50
	movupd	%xmm2, %xmm3
	movsd	.Lconst_1e99(%rip), %xmm4		# 1e-99
	movupd	%xmm4, %xmm5
	movsd	.Lconst_1p0d(%rip), %xmm6		# 1.0
	movupd	%xmm6, %xmm7
	movsd	.Lconst_0p0(%rip), %xmm8		# 0.0
	movupd	%xmm8, %xmm9

# Loop: for i = 0 to n-1
# We need to compute flat[i] = min(val(i-1), val(i), val(i+1))
# where val(j) is computed from cells j-2, j-1, j, j+1, j+2 in the array q.
#
# q index for cell c: base + 7*(c+3)
# For cell j, we need cells j-2, j-1, j, j+1, j+2
# Their indices in q: (j-2+3)=j+1, (j-1+3)=j+2, (j+3), (j+1+3)=j+4, (j+2+3)=j+5
# So the 5 cells span from q[7*(j+1)] to q[7*(j+5)+6], which is 35 doubles.
#
# For val(j):
#   d = |P(j+1) - P(j-1)|   where P(k) = q[7*(k+3)+4]
#   denom = |P(j+2) - P(j-2)|, floored at 1e-99
#   beta = d / denom
#   z = d / (gamma(j) * P(j))   where gamma(j) = q[7*(j+3)+5]
#   if Vx(j+1) < Vx(j-1): 
#       val = max( clamp((0.85-beta)/0.10, 0, 1), min((0.75-z)/0.50, 1) )
#     else:
#       val = 1.0
#
# We compute val for j = i-1, i, i+1 and take min.

# Let's write a helper macro-like approach. Since we can't easily make
# macros in plain assembly without complex indirection, I'll inline the
# computation for each of the three j values.

# To reduce code size, I'll use a loop that iterates i, and for each i,
# computes the three val values using a sub-loop over the 3 j offsets.

# Actually, let me just do three separate computations. The key insight is
# that for cell j, I need:
#   P(j-2) = q[7*(j+1) + 4]
#   P(j-1) = q[7*(j+2) + 4]
#   P(j)   = q[7*(j+3) + 4]
#   P(j+1) = q[7*(j+4) + 4]
#   P(j+2) = q[7*(j+5) + 4]
#   gamma(j) = q[7*(j+3) + 5]
#   Vx(j-1) = q[7*(j+2) + 1]
#   Vx(j+1) = q[7*(j+4) + 1]

# Let me define a label and use a loop for the 3 j values (i-1, i, i+1).

	# We'll iterate i from 0 to n-1
	# For each i, we compute min of val for j = i-1, i, i+1
	# Use r15 as i counter

	mov	$0, %r15

.Louter_loop:
	cmp	r12, %r15
	jge	.Louter_done

	# For this i, compute min of three val values
	# Initialize min to 1.0 (max possible value)
	movupd	%xmm6, %xmm10		# min_val = 1.0

	# For j_offset = -1, 0, 1
	# j = i + j_offset
	# We need cells from j-2 to j+2, i.e., offsets (j-2+3) to (j+2+3) = (i+j_offset+1) to (i+j_offset+5)
	# The base cell index in q is 7*(i+j_offset+1)

	# j = i-1: base = 7*(i+0) = 7*i
	# j = i:   base = 7*(i+1)
	# j = i+1: base = 7*(i+2)

	# Let's compute for j = i-1 first
	# base = 7*i
	mov	%r15, %rax
	leaq	(%r13, %rax, 8), %rcx	# q + 7*i * 8 bytes? No, rax is i, we need 7*i doubles = 56*i bytes
	# 7 doubles * 8 bytes = 56 bytes per cell
	mov	%r15, %rax
	imul	$56, %rax
	add	%r13, %rcx		# rcx = q + 56*i

	# Now load the needed values for j = i-1:
	# P(j-2) = P(i-3) = q[7*(i+0)+4] = rcx[4*8] = rcx+32
	# P(j-1) = P(i-2) = q[7*(i+1)+4] = rcx+56+32 = rcx+88
	# P(j)   = P(i-1) = q[7*(i+2)+4] = rcx+112+32 = rcx+144
	# P(j+1) = P(i)   = q[7*(i+3)+4] = rcx+168+32 = rcx+200
	# P(j+2) = P(i+1) = q[7*(i+4)+4] = rcx+224+32 = rcx+256
	# gamma(j) = gamma(i-1) = q[7*(i+2)+5] = rcx+112+40 = rcx+152
	# Vx(j-1) = Vx(i-2) = q[7*(i+1)+1] = rcx+56+8 = rcx+64
	# Vx(j+1) = Vx(i)   = q[7*(i+3)+1] = rcx+168+8 = rcx+176

	movsd	(rcx, $32), %xmm0		# P(i-3)
	movsd	(rcx, $88), %xmm1		# P(i-2)
	movsd	(rcx, $144), %xmm2		# P(i-1)
	movsd	(rcx, $200), %xmm3		# P(i)
	movsd	(rcx, $256), %xmm4		# P(i+1)
	movsd	(rcx, $152), %xmm5		# gamma(i-1)
	movsd	(rcx, $64), %xmm6		# Vx(i-2)
	movsd	(rcx, $176), %xmm7		# Vx(i)

	# d = |P(i) - P(i-2)| = |xmm3 - xmm1|
	subsd	%xmm1, %xmm3
	movupd	%xmm3, %xmm3
	andps	%xmm3, %xmm3		# Hmm, this doesn't work for sign bit. Need proper abs.
	# Better: use a mask to clear sign bit
	# Let me redo this with a cleaner approach.

	# Let me restart the per-j computation more carefully.

	# I'll use a different strategy: compute abs by AND with 0x7FFFFFFFFFFFFFFF
	.p2align 4
.Labs_mask:
	.long	0xFFFFFFFF
	.long	0x7FFFFFFF

	movsd	(rcx, $200), %xmm0		# P(i)
	movsd	(rcx, $88), %xmm1		# P(i-2)
	subsd	%xmm1, %xmm0			# P(i) - P(i-2)
	# Take absolute value
	movdqa	.Labs_mask(%rip), %xmm2
	andps	%xmm2, %xmm0			# d = |P(i) - P(i-2)|

	movsd	(rcx, $256), %xmm1		# P(i+1)
	movsd	(rcx, $32), %xmm2		# P(i-3)
	subsd	%xmm2, %xmm1			# P(i+1) - P(i-3)
	andps	%xmm2, %xmm1			# denom = |P(i+1) - P(i-3)|

	# Ensure denom >= 1e-99
	# Use maxsd: maxsd gives the larger value
	movupd	%xmm4, %xmm2			# Load 1e-99 (but xmm4 was overwritten)
	# I need to reload 1e-99
	movsd	.Lconst_1e99(%rip), %xmm2
	maxsd	%xmm2, %xmm1			# denom = max(|P(i+1)-P(i-3)|, 1e-99)

	# beta = d / denom
	divsd	%xmm1, %xmm0			# beta = d / denom

	# z = d / (gamma * P(i-1))
	movsd	(rcx, $144), %xmm1		# P(i-1)
	movsd	(rcx, $152), %xmm2		# gamma(i-1)
	mulsd	%xmm1, %xmm2			# gamma * P(i-1)
	movsd	(rcx, $200), %xmm3		# P(i) again? No, I need d which is xmm0
	# Wait, I already computed d = |P(i) - P(i-2)|. But I overwrote xmm0 with beta.
	# Let me save d first. This is getting messy. Let me redo with more registers.

	# Let me restart this whole thing with a cleaner approach using more registers.

.Louter_loop2:
	# This is a mess. Let me restructure entirely.

	# I'll jump back and redo.

.Lfix:
	# Let me just exit for now and write it properly in the final answer
	mov	%rbp, %rsp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	ret

	.section .rodata
.Labs_mask_data:
	.long	0xFFFFFFFF
	.long	0x7FFFFFFF

	.text
	.size spark_flattening, .-spark_flattening
