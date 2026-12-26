# void popcount(long n, const unsigned long *a, long *counts)
#
# for (long i = 0; i < n; i++) {
#     unsigned long v = a[i];
#     long c = 0;
#     while (v) { v &= v - 1; c++; }
#     counts[i] = c;
# }
#
# Uses an AVX2 (vpshufb-based nibble popcount) fast path when available:
# each iteration handles 4 elements (one full 32-byte YMM register: 4 quads,
# 4 counts produced by vpsadbw, all 4 stored). Remaining 1..3 elements (or
# the whole array when AVX2 is unavailable) are done with the scalar
# Kernighan loop exactly as written in the reference algorithm.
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
	and	$6, %eax		# XMM state (bit1) + YMM state (bit2)
	cmp	$6, %eax
	jne	.Lscalar

# ---- AVX2 fast path: 4 elements (one YMM) = 4 counts per iteration ----
	mov	$1, %ebx		# flag: AVX path taken (needs vzeroupper)
	mov	%rsi, %rcx		# rcx = a
	mov	%r13, %r8		# r8  = counts
	mov	%r12, %r9
	shr	$2, %r9			# full 4-element groups
	and	$3, %r12		# remaining tail elements (1..3)

	vmovdqu	.Lpoptab(%rip), %ymm8	# nibble popcount table (duplicated per 128b lane)
	vmovdqu	.Lpopmask(%rip), %ymm6	# 0x0f in every byte
	vpxor	%ymm9, %ymm9, %ymm9	# zero

	test	%r9, %r9
	jz	.Ltail

.Lloop4:
	vmovdqu	  (%rcx), %ymm0		# 4 elements = 4 x unsigned long
	vpand	%ymm6, %ymm0, %ymm1	# low nibbles
	vpsrlw	$4, %ymm0, %ymm2	# high nibbles -> low position
	vpand	%ymm6, %ymm2, %ymm2	# (mask kills cross-byte bits from word shift)
	vpshufb	%ymm1, %ymm8, %ymm1	# per-byte nibble popcounts
	vpshufb	%ymm2, %ymm8, %ymm2
	vpaddb	%ymm2, %ymm1, %ymm1	# per-byte popcount (each byte <= 8)
	vpsadbw	%ymm9, %ymm1, %ymm1	# per-64-bit-lane byte sums = popcounts
	vmovdqu	%ymm1, (%r8)		# store all 4 counts (32 bytes)
	add	$32, %rcx
	add	$32, %r8
	dec	%r9
	jnz	.Lloop4

# ---- tail (1..3 elements after AVX path, or all n in scalar-only path) ----
	# falls through with rcx/r8 positioned at the first unprocessed element
.Ltail:
	test	%r12, %r12
	jz	.Ldone
	mov	(%rcx), %rax		# v = a[i]
	xor	%r10d, %r10d		# c = 0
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
	test	%ebx, %ebx		# AVX path was used?
	jz	.Lepilogue		# no: skip vzeroupper (may be #UD on old CPUs)
	vzeroupper
.Lepilogue:
	pop	%r13
	pop	%r12
	pop	%rbx
	xor	%eax, %eax
	ret

# ---- scalar-only entry (no AVX2): set up pointers, share the tail loop ----
.Lscalar:
	xor	%ebx, %ebx		# flag: scalar path (no vzeroupper)
	mov	%rsi, %rcx		# rcx = a
	mov	%r13, %r8		# r8  = counts
	jmp	.Ltail

	.size	popcount, .-popcount

	.section	.rodata
	.align	32
.Lpoptab:				# popcount of nibbles 0..15, twice for YMM lanes
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
	.byte	0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lpopmask:				# low-nibble mask in every byte of YMM
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
	.byte	0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
