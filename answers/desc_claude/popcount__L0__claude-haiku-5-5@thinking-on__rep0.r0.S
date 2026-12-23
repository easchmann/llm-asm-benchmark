	.text
	.globl popcount
	.type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
#
# Main loop: 4 elements per iteration with AVX2. Each 64-bit element is split
# into nibbles, looked up with VPSHUFB in a 16-entry popcount table, and the
# per-byte counts are summed per qword with VPSADBW against zero.
# Remaining elements (0-3) are handled with a scalar Kernighan loop.

popcount:
	test	%rdi, %rdi
	jle	.Ldone

	xor	%ecx, %ecx			# i = 0
	lea	-4(%rdi), %r8			# last index where a full group of 4 fits: i <= n-4

	vmovdqa	.Lnibtbl(%rip), %ymm6		# nibble popcount table, both 128-bit lanes
	vmovdqa	.Lnibmask(%rip), %ymm7		# 0x0f in every byte
	vpxor	%ymm5, %ymm5, %ymm5		# zero for VPSADBW

.Lvec:
	cmp	%r8, %rcx
	jg	.Ltail

	vmovdqu	(%rsi,%rcx,8), %ymm0		# load 4 x unsigned long

	vpand	%ymm7, %ymm0, %ymm1		# low nibbles
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2		# high nibbles

	vpshufb	%ymm1, %ymm6, %ymm1		# popcount of low nibbles
	vpshufb	%ymm2, %ymm6, %ymm2		# popcount of high nibbles
	vpaddb	%ymm2, %ymm1, %ymm1		# per-byte popcount (0..8)

	vpsadbw	%ymm5, %ymm1, %ymm1		# sum bytes within each qword
	vmovdqu	%ymm1, (%rdx,%rcx,8)		# store 4 x long

	add	$4, %rcx
	jmp	.Lvec

# Scalar tail: remaining elements, i < n
.Ltail:
	cmp	%rdi, %rcx
	jge	.Ldone

	mov	(%rsi,%rcx,8), %rax
	xor	%r9d, %r9d			# c = 0
.Lbit:
	test	%rax, %rax
	jz	.Lstore
	lea	-1(%rax), %r10
	and	%r10, %rax			# v &= v - 1
	inc	%r9				# c++
	jmp	.Lbit
.Lstore:
	mov	%r9, (%rdx,%rcx,8)
	inc	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	popcount, .-popcount

	.section	.rodata
	.balign	32
.Lnibtbl:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask:
	.rept	32
	.byte	0x0f
	.endr

	.section	.note.GNU-stack,"",@progbits
