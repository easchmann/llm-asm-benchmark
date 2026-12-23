# void popcount(long n, const unsigned long *a, long *counts)
#
# for (long i = 0; i < n; i++) {
#     unsigned long v = a[i];
#     long c = 0;
#     while (v) { v &= v - 1; c++; }
#     counts[i] = c;
# }
#
# Uses an AVX2 (vpshufb-based nibble popcount) fast path when available,
# otherwise falls back to a scalar loop implementing the algorithm as given.
# AT&T syntax, GNU assembler, System V AMD64 ABI.

	.text
	.globl popcount
	.type popcount, @function
popcount:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdx, %r13		# r13 = counts (cpuid clobbers rdx)
	mov	%rdi, %r12		# r12 = n

# ---- runtime CPU/OS feature detection (AVX2 through SSE/AVX state enabled) ----
	mov	$1, %eax
	cpuid				# eax = max leaf, ecx = features leaf 1
	test	$(1 << 27), %ecx	# OSXSAVE ?
	jz	.Lscalar
	cmp	$7, %eax
	jb	.Lscalar		# leaf 7 unavailable
	mov	$7, %eax
	xor	%ecx, %ecx
	cpuid
	test	$(1 << 5), %ebx		# AVX2 ?
	jz	.Lscalar
	xor	%ecx, %ecx		# XCR0
	xgetbv
	and	$6, %eax		# XMM state (bit0... bit1) + YMM state (bit2)
	cmp	$6, %eax
	jne	.Lscalar

# ---- AVX2 fast path: 4 x 32 bytes per iteration, 32 bytes of counts out ----
	mov	%rsi, %rcx		# rcx = a
	mov	%r13, %r8		# r8  = counts
	mov	%r12, %r9
	shr	$2, %r9			# full 4-element quads
	and	$3, %r12		# remaining tail elements

	vpxor	%ymm4, %ymm4, %ymm4	# (also warms up the state)
	vmovdqu	.Lpoptab(%rip), %ymm8	# nibble popcount table (per 128b lane)
	vmovdqu	.Lpopmask(%rip), %ymm6	# 0x0f in every byte
	vpxor	%ymm9, %ymm9, %ymm9	# zero

	test	%r9, %r9
	jz	.Ltail

.Lloop4:
	vmovdqu	  (%rcx), %ymm0
	vmovdqu	 32(%rcx), %ymm1
	vmovdqu	 64(%rcx), %ymm2
	vmovdqu	 96(%rcx), %ymm3

	# popcount ymm0 -> accumulator
	vpand	%ymm6, %ymm0, %ymm5	# low nibbles
	vpsrlw	$4, %ymm0, %ymm7	# high nibbles -> low position
	vpand	%ymm6, %ymm7, %ymm7
	vpshufb	%ymm5, %ymm8, %ymm5	# nibble popcounts
	vpshufb	%ymm7, %ymm8, %ymm7
	vpaddb	%ymm5, %ymm4, %ymm4
	vpaddb	%ymm7, %ymm4, %ymm4

	# popcount ymm1 -> accumulator
	vpand	%ymm6, %ymm1, %ymm5
	vpsrlw	$4, %ymm1, %ymm7
	vpand	%ymm6, %ymm7, %ymm7
	vpshufb	%ymm5, %ymm8, %ymm5
	vpshufb	%ymm7, %ymm8, %ymm7
	vpaddb	%ymm5, %ymm4, %ymm4
	vpaddb	%ymm7, %ymm4, %ymm4

	# popcount ymm2 -> accumulator
	vpand	%ymm6, %ymm2, %ymm5
	vpsrlw	$4, %ymm2, %ymm7
	vpand	%ymm6, %ymm7, %ymm7
	vpshufb	%ymm5, %ymm8, %ymm5
	vpshufb	%ymm7, %ymm8, %ymm7
	vpaddb	%ymm5, %ymm4, %ymm4
	vpaddb	%ymm7, %ymm4, %ymm4

	# popcount ymm3 -> accumulator
	vpand	%ymm6, %ymm3, %ymm5
	vpsrlw	$4, %ymm3, %ymm7
	vpand	%ymm6, %ymm7, %ymm7
	vpshufb	%ymm5, %ymm8, %ymm5
	vpshufb	%ymm7, %ymm8, %ymm7
	vpaddb	%ymm5, %ymm4, %ymm4
	vpaddb	%ymm7, %ymm4, %ymm4

	# vpsadbw vs. zero sums the 8 per-byte counts of each 64-bit lane,
	# i.e. each lane becomes the popcount of the corresponding element.
	vpsadbw	%ymm9, %ymm4, %ymm4
	vmovdqu	%ymm4, (%r8)		# store 4 counts at once

	add	$128, %rcx
	add	$32, %r8
	dec	%r9
	jnz	.Lloop4

# ---- tail (1..3 elements) and scalar fallback loop ----
.Ltail:
	test	%r12, %r12
	jz	.Ldone
	xor	%r10d, %r10d		# c = 0
	mov	(%rcx), %rax		# v = a[i]
.Lclear:
	test	%rax, %rax
	jz	.Lstore
	mov	%rax, %r11
	dec	%r11			# v - 1
	and	%r11, %rax		# v &= v - 1
	inc	%r10
	jmp	.Lclear
.Lstore:
	mov	%r10, (%r8)		# counts[i] = c
	add	$8, %rcx
	add	$8, %r8
	dec	%r12
	jnz	.Ltail

.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	xor	%eax, %eax
	ret

# ---- scalar-only entry (no AVX2): set up pointers, share the tail loop ----
.Lscalar:
	mov	%rsi, %rcx		# rcx = a
	mov	%r13, %r8		# r8  = counts
	jmp	.Ltail

	.section	.rodata
	.align	32
.Lpoptab:				# popcount of nibbles 0..15, twice for YMM
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lpopmask:				# low-nibble mask in every byte of YMM
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
