	.file	"prefix_sum.S"
	.text

# void prefix_sum(long n, const long *a, long *out);
#
#   %rdi = n  (n >= 1)
#   %rsi = a
#   %rdx = out
#
# Inclusive prefix sum: out[i] = a[0] + ... + a[i].
#
# Strategy: process 4 elements (one 256-bit register) per iteration.
# Inside a 32-byte block the inclusive scan is computed with two
# "shift-and-add" rounds (vpermq + vpblendd zeroes the shifted-in lanes,
# then vpaddq).  The scalar carry is broadcast in %ymm3 and added to all
# lanes, the block is stored, and the last lane (the block's total) becomes
# the new carry.  The leftover n mod 4 elements (0..3) use a scalar loop.
#
# Blend convention (AT&T operand order is reversed wrt Intel):
#   vpblendd $mask, %ymmZ, %ymmS, %ymmD
# == Intel "vpblendd ymmD, ymmS, ymmZ, mask": dwords whose mask bit is 1
#    are taken from %ymmZ (the zero vector), the others from %ymmS.
#
# NOTE (fix vs. the previous version): no instruction is encoded as AVX-512.
# In particular "vpbroadcastq %rax,%ymm3" must never be used (GAS emits an
# EVEX / AVX-512VL encoding of it, which SIGILLs without AVX-512).  The carry
# broadcast lives in %ymm3 and is updated with vpermq $0xFF; %rax receives an
# ordinary VEX/SSE2 "vmovq %xmm3,%rax" copy.

	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# scalar carry = 0
	movq	%rdi, %r8
	shrq	$2, %r8			# B = n >> 2  (number of 32-byte blocks)

	vpxor	%ymm2, %ymm2, %ymm2	# zero vector, reused for the shift blends
	vpxor	%ymm3, %ymm3, %ymm3	# broadcast of the carry (0 at the start)

	testq	%r8, %r8
	jz	.Ltail			# n < 4 -> only the scalar tail runs

	.p2align 4
.Lblock:
	vmovdqu	(%rsi), %ymm0		# [x0, x1, x2, x3]

	# --- round 1: shifted add by one lane -----------------------------
	vpermq	$0x90, %ymm0, %ymm1	# [x0, x0, x1, x2]
	vpblendd $0x03, %ymm2, %ymm1, %ymm1	# zero lane 0 -> [0, x0, x1, x2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [x0, x0+x1, x1+x2, x2+x3]

	# --- round 2: shifted add by two lanes ---------------------------
	vpermq	$0x40, %ymm0, %ymm1	# [v0, v0, v0, v1]
	vpblendd $0x0F, %ymm2, %ymm1, %ymm1	# zero lanes 0,1 -> [0, 0, v0, v1]
	vpaddq	%ymm1, %ymm0, %ymm0
	# ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

	# --- add the running carry and store -----------------------------
	vpaddq	%ymm3, %ymm0, %ymm0	# %ymm3 = broadcast of carry
	vmovdqu	%ymm0, (%rdx)

	# --- new carry = last lane of the block --------------------------
	vpermq	$0xFF, %ymm0, %ymm3	# all lanes <- lane 3 = new carry
	vmovq	%xmm3, %rax		# scalar copy for the tail

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r8
	jnz	.Lblock

	# --- scalar tail: remaining n & 3 elements -----------------------
.Ltail:
	movq	%rdi, %rcx
	andl	$3, %ecx		# tail length, 0..3
	jz	.Ldone
.LtailLoop:
	movq	(%rsi), %r8
	addq	%r8, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.LtailLoop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
