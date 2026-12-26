	.text
	.globl	popcount
	.type	popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n (>= 1)
#   rsi = a
#   rdx = counts
#
# Kernel: AVX2 nibble-lookup popcount, 4 qwords per iteration.
#   per byte: popcnt(byte) = table[byte & 0xF] + table[byte >> 4]
#   vpsadbw against zero reduces each qword's 8 byte counts to one sum.
# Tail (n % 4 elements) uses the reference Kernighan loop (v &= v-1).
#
# Register use:
#   rcx = element index i
#   r8  = n4 = n & -4  (vector loop bound)
#   ymm6 = nibble popcount table (duplicated in both 128-bit lanes)
#   ymm7 = 0x0F in all bytes
#   ymm8 = zero (vpsadbw operand)
#   rax, r9, r10 = tail scratch (v, c, v-1)
# No callee-saved registers touched, no stack use, no calls.

popcount:
	mov	%rdi, %r8
	and	$-4, %r8		# r8 = n rounded down to multiple of 4
	xor	%ecx, %ecx		# i = 0
	test	%r8, %r8
	jz	.Ltail_check		# n < 4: no vector iterations

	vmovdqa	.LC_table(%rip), %ymm6
	vmovdqa	.LC_mask(%rip), %ymm7
	vpxor	%ymm8, %ymm8, %ymm8

	.p2align 4
.Lvec:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# a[i..i+3]
	vpsrlw	$4, %ymm0, %ymm1	# high nibbles (with cross-byte junk)
	vpand	%ymm7, %ymm1, %ymm1	# clean high nibbles
	vpand	%ymm7, %ymm0, %ymm2	# low nibbles
	vpshufb	%ymm2, %ymm6, %ymm3	# popcounts of low nibbles
	vpshufb	%ymm1, %ymm6, %ymm4	# popcounts of high nibbles
	vpaddb	%ymm4, %ymm3, %ymm5	# per-byte popcounts (0..8)
	vpsadbw	%ymm8, %ymm5, %ymm0	# per-qword popcounts (0..64)
	vmovdqu	%ymm0, (%rdx,%rcx,8)	# counts[i..i+3]
	add	$4, %rcx
	cmp	%r8, %rcx
	jl	.Lvec

.Ltail_check:
	cmp	%rdi, %rcx
	jge	.Ldone

	.p2align 4
.Ltail_body:
	mov	(%rsi,%rcx,8), %rax	# v = a[i]
	xor	%r9d, %r9d		# c = 0
	test	%rax, %rax
	jz	.Lstore			# while (v)
.Lclear_bit:
	lea	-1(%rax), %r10		# v - 1
	inc	%r9			# c++  (before AND: inc clobbers ZF)
	and	%r10, %rax		# v &= v - 1
	jnz	.Lclear_bit
.Lstore:
	mov	%r9, (%rdx,%rcx,8)	# counts[i] = c
	inc	%rcx
	cmp	%rdi, %rcx
	jl	.Ltail_body

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.LC_table:				# popcount of each nibble 0..15
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LC_mask:				# 0x0F in every byte
	.byte	15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
	.byte	15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15

	.section .note.GNU-stack,"",@progbits
