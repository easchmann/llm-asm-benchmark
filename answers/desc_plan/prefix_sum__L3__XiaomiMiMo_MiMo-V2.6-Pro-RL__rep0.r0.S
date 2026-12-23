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
# Strategy: process 4 elements (one 256-bit register) at a time.
# Inside one 32-byte block the inclusive scan is computed with two
# "shift-and-add" rounds (vpermq + vpblendd to shift in zeros + vpaddq),
# the scalar carry is broadcast and added, the block is stored, and the
# last lane (which is the block total) becomes the new carry.
# The leftover n mod 4 elements (0..3) are done with a scalar loop.
#
# Blend convention used below (AT&T operand order is reversed wrt Intel):
#   vpblendd $mask, %ymmZ, %ymmS, %ymmD
# corresponds to Intel "vpblendd ymmD, ymmS, ymmZ, mask", i.e. dwords whose
# mask bit is 1 are taken from %ymmZ (our zero vector), the others from %ymmS.

	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# carry = 0
	movq	%rdi, %r8
	shrq	$2, %r8			# B = n >> 2  (number of 32-byte blocks)
	vpxor	%ymm2, %ymm2, %ymm2	# zero vector, reused for the shifts
	testq	%r8, %r8
	jz	.Ltail			# n < 4 -> only the scalar tail runs

	.p2align 4
.Lblock:
	vmovdqu	(%rsi), %ymm0		# [x0, x1, x2, x3]

	# --- round 1: shift left by one qword lane -------------------------
	vpermq	$0x90, %ymm0, %ymm1	# [x0, x0, x1, x2]
	vpblendd $0x03, %ymm2, %ymm1, %ymm1	# zero lane 0 -> [0, x0, x1, x2]
	vpaddq	%ymm1, %ymm0, %ymm0	# [x0, x0+x1, x1+x2, x2+x3]

	# --- round 2: shift left by two qword lanes -----------------------
	vpermq	$0x40, %ymm0, %ymm1	# [v0, v0, v0, v1]
	vpblendd $0x0F, %ymm2, %ymm1, %ymm1	# zero lanes 0,1 -> [0, 0, v0, v1]
	vpaddq	%ymm1, %ymm0, %ymm0
	# ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

	# --- add the running carry to every lane, store --------------------
	vpbroadcastq	%rax, %ymm3
	vpaddq	%ymm3, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx)

	# --- new carry = last lane of the block ---------------------------
	vpermq	$0xFF, %ymm0, %ymm1	# all lanes <- lane 3
	vmovq	%xmm1, %rax		# carry = out[block_end]
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%r8
	jnz	.Lblock

	# --- scalar tail: remaining n & 3 elements ------------------------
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
