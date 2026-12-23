# void prefix_sum(long n, const long *a, long *out)
#
# Computes the inclusive prefix sum of a[0..n-1] into out[0..n-1]:
#   s = 0; for i in 0..n-1: s += a[i]; out[i] = s;
#
# Uses AVX2: processes 4 elements per iteration. Each block is scanned
# in-register (Hillis-Steele), the running carry is added, and the block
# total becomes the new carry. Remaining 0-3 elements handled scalarly.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# %rdi = n (>= 1), %rsi = a, %rdx = out

	# Load the shuffle control for the "shift left by one 4-byte-lane? no --
	# shift qwords toward higher lanes with zero fill" step:
	#   vpshufb (per-128-bit-lane) with this control produces from
	#   [x0,x1,x2,x3] the vector [0,x0,x1,x2].
	vmovdqu	.Lshf1(%rip), %ymm8

	xor	%r10d, %r10d		# carry = 0

	mov	%rdi, %rcx
	shr	$2, %rcx		# number of full 4-element blocks
	mov	%rdi, %r9
	and	$3, %r9			# tail element count (n & 3)

	test	%rcx, %rcx
	jz	.Ltail

	# ---------------- 4-elements-per-iteration main loop ----------------
.Lvec:
	vmovdqu	(%rsi), %ymm0		# ymm0 = [x0,x1,x2,x3]

	# ymm1 = [0,x0,x1,x2]
	vpshufb	%ymm8, %ymm0, %ymm1

	# ymm0 = [x0, x0+x1, x1+x2, x2+x3]   (partial step, distance 1)
	vpaddq	%ymm1, %ymm0, %ymm0

	# ymm1 = [0,0, x0, x0+x1]  (distance-2 shifted copy, zero-filled low half)
	vperm2i128 $0x08, %ymm0, %ymm0, %ymm1

	# ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]  (in-block inclusive scan)
	vpaddq	%ymm1, %ymm0, %ymm0

	# Add running carry from previous blocks to all four lanes.
	vmovq	%r10, %xmm2
	vpbroadcastq %xmm2, %ymm2
	vpaddq	%ymm2, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx)

	# New carry = total of this block = lane 3 of ymm0 (already includes
	# the incoming carry).  Extract it into %r10.
	vextracti128 $1, %ymm0, %xmm2
	vpshufd	$0xee, %xmm2, %xmm2	# qword3 -> qword0
	vmovq	%xmm2, %r10

	add	$32, %rsi
	add	$32, %rdx
	dec	%rcx
	jnz	.Lvec

	# ---------------- scalar tail (n % 4 elements) ----------------
.Ltail:
	test	%r9, %r9
	jz	.Ldone
	mov	(%rsi), %rax
	add	%rax, %r10
	mov	%r10, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%r9
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, . - prefix_sum

# Control bytes for vpshufb (applied independently per 128-bit lane):
#   bytes  0-7  : 0x80 -> zero          (dst qword0 = 0)
#   bytes  8-15 : 0x00 -> lane0 byte 0  (dst qword1 = x0)
#   bytes 16-23 : 0x00 -> lane1 byte 0  (dst qword2 = x1)
#   bytes 24-31 : 0x08 -> lane1 byte 8  (dst qword3 = x2)
	.section .rodata
	.align 32
.Lshf1:
	.byte	0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80
	.byte	0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
	.byte	0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
	.byte	0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08

	.section	.note.GNU-stack,"",@progbits
