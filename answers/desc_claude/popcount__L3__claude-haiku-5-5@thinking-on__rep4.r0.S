# popcount(long n, const unsigned long *a, long *counts)
# x86-64 Linux, System V ABI, GNU as (AT&T syntax)
#
# Uses AVX2 (vpshufb/vpsadbw) with a nibble lookup table:
#   - split each byte into low and high nibbles
#   - look up each nibble's popcount with vpshufb
#   - add the two byte counts (each byte holds at most 8)
#   - vpsadbw against zero sums each group of 8 bytes into one
#     64-bit lane, which is exactly the popcount of that qword
#
# Registers: rdi = n, rsi = a, rdx = counts, rcx = index
#            r8  = n rounded down to a multiple of 4
# Only caller-saved registers are used, so nothing needs saving.

	.section .rodata
	.p2align 5
popcnt_lut:
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

	.text
	.globl popcount
	.type popcount, @function
popcount:
	# Constants: ymm1 = 0x0f in every byte, ymm3 = nibble LUT, ymm5 = 0
	mov	$0x0f0f0f0f, %eax
	vmovd	%eax, %xmm1
	vpbroadcastd	%xmm1, %ymm1
	vmovdqa	popcnt_lut(%rip), %ymm3
	vpxor	%xmm5, %xmm5, %xmm5

	xor	%ecx, %ecx		# i = 0
	mov	%rdi, %r8
	and	$-4, %r8		# r8 = n & ~3 (end of 4-wide blocks)

	# ---- Main loop: 4 elements per iteration (one ymm) ----
vec_loop:
	cmp	%r8, %rcx
	jae	vec_done
	vmovdqu	(%rsi,%rcx,8), %ymm0	# load 4 qwords
	vpsrlw	$4, %ymm0, %ymm2	# shift high nibbles down
	vpand	%ymm1, %ymm0, %ymm0	# low nibbles
	vpand	%ymm1, %ymm2, %ymm2	# high nibbles
	vpshufb	%ymm0, %ymm3, %ymm0	# popcount of low nibbles
	vpshufb	%ymm2, %ymm3, %ymm2	# popcount of high nibbles
	vpaddb	%ymm2, %ymm0, %ymm0	# per-byte popcount (0..8)
	vpsadbw	%ymm5, %ymm0, %ymm0	# sum bytes within each qword
	vmovdqu	%ymm0, (%rdx,%rcx,8)	# store 4 counts
	add	$4, %rcx
	jmp	vec_loop
vec_done:

	# ---- Tail: remaining 0..3 elements, one at a time in xmm ----
tail_loop:
	cmp	%rdi, %rcx
	jae	done
	vmovq	(%rsi,%rcx,8), %xmm0
	vpsrlw	$4, %xmm0, %xmm2
	vpand	%xmm1, %xmm0, %xmm0
	vpand	%xmm1, %xmm2, %xmm2
	vpshufb	%xmm0, %xmm3, %xmm0
	vpshufb	%xmm2, %xmm3, %xmm2
	vpaddb	%xmm2, %xmm0, %xmm0
	vpsadbw	%xmm5, %xmm0, %xmm0
	vmovq	%xmm0, (%rdx,%rcx,8)
	inc	%rcx
	jmp	tail_loop

done:
	vzeroupper
	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
