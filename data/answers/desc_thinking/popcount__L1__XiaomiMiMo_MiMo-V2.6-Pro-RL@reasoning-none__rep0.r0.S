	.text
	.globl popcount
	.type popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * Convert empirical logic to native architecture instructions.
 *
 * Algorithm:
 * 1. Use AVX2 for data parallelism to process 8 64-bit integers at once.
 * 2. Use integer arithmetic to perform "SWAR" (SIMD Within A Register) population counts,
 *    avoiding the latency of lookup tables or scalar bit-scanning loops.
 * 3. The mask 0x5555... isolates even bits; 0x3333... isolates 2-bit groups.
 * 4. The mask 0x0f0f... isolates nibbles.
 * 5. Multiplication (vpmullw) mixes these nibbles to sum all nibbles into the
 *    low byte of the element, resulting in the total population count.
 * 6. Unpack the 64-bit counts to store into the `long` output array.
 */

popcount:
	# Registers:
	# %rdi - n (elements remaining)
	# %rsi - input pointer (a)
	# %rdx - output pointer (counts)
	
	# Check if n < 8 to handle tail with scalar code
	cmpq	$8, %rdi
	jl	.Ltail
	
	# Initialize constants (Broadcast the masks as 64-bit doubles/quadwords)
	# Note: Using qbroadcast with 32-bit immediates is not possible directly in AT&T
	# syntax as easily, so we use memory constants or construct via GPR loads + broadcast.
	# For efficiency and standard linking, we define constant pools at the end.
	
	vpbroadcastq	.LC0(%rip), %ymm8  # 0x5555555555555555
	vpbroadcastq	.LC1(%rip), %ymm9  # 0x3333333333333333
	vpbroadcastq	.LC2(%rip), %ymm10 # 0x0f0f0f0f0f0f0f0f
	vpbroadcastq	.LC3(%rip), %ymm11 # 0x0000010101010101
	
	# Align pointers to 32 bytes for vmovdqu (Unaligned is fine on modern HW
	# but necessary logic handles logic correctness regardless)

.Lloop_avx2:
	# Only process AVX2 if we have at least 8 elements left
	cmpq	$8, %rdi
	jl	.Ltail
	
	# Load 8 unsigned longs (512 bits total, stored in 2x YMM)
	vmovdqu	(%rsi), %ymm0       # low 4 qwords
	vmovdqu	32(%rsi), %ymm1     # high 4 qwords
	
	# Step 1: x = (x & 0x5555...) + ((x >> 1) & 0x5555...)
	# Count bits in pairs
	
	# Low 4 qwords
	vpsrlq	$1, %ymm0, %ymm2
	vpand	%ymm8, %ymm0, %ymm3
	vpand	%ymm8, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm0
	
	# High 4 qwords
	vpsrlq	$1, %ymm1, %ymm2
	vpand	%ymm8, %ymm1, %ymm3
	vpand	%ymm8, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm1
	
	# Step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	# Count bits in nibbles
	
	# Low 4 qwords
	vpsrlq	$2, %ymm0, %ymm2
	vpand	%ymm9, %ymm0, %ymm3
	vpand	%ymm9, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm0
	
	# High 4 qwords
	vpsrlq	$2, %ymm1, %ymm2
	vpand	%ymm9, %ymm1, %ymm3
	vpand	%ymm9, %ymm2, %ymm2
	vpaddq	%ymm2, %ymm3, %ymm1
	
	# Step 3: x = x + (x >> 4)
	# Sum nibbles into bytes
	# Note: x >> 4 doesn't need mask because higher nibbles are 0
	# But strictly SWAR says (x & 0x0f) + ((x >> 4) & 0x0f)
	
	# Low 4 qwords
	vpsrlq	$4, %ymm0, %ymm2
	vpaddq	%ymm0, %ymm2, %ymm0
	vpand	%ymm10, %ymm0, %ymm0
	
	# High 4 qwords
	vpsrlq	$4, %ymm1, %ymm2
	vpaddq	%ymm1, %ymm2, %ymm1
	vpand	%ymm10, %ymm1, %ymm1
	
	# Step 4: Multiply to sum bytes
	# x * 0x01010101... >> 56
	# In integer domain, we do pmullw or pmullq (if AVX512, which we don't have).
	# However, since we only need the low byte of the result to be correct (sum < 64),
	# pmullw (16-bit multiply) is sufficient because the sum of bytes is at most 64.
	# Wait, we need to sum 8 bytes. Max sum is 64. 16-bit multiply wraps? 
	# Processing 0x0101... with pmullw:
	# Elements are 64-bit. We treat them as 4x u16.
	# 0x0101 * (b0 + b1*256) = b0 + b1*256 + b0*256 + b1*65536.
	# We want b0+b1. This formula works if we only care about the low byte of the 64-bit result?
	# No, standard SWAR uses 0x01010101... multiplication.
	# With pmullw (16-bit), the cross terms (b1*256) will bleed into bits 8-15.
	# To avoid this, we zero the second byte of every word first? 
	# No, the standard logic is:
	# (x * 0x0101010101010101) >> 56
	# Since we are constrained to SSE2/AVX2 (no 64-bit multiply), we can:
	# 1. Sum 16-bit words: (x * 0x0001000100010001) >> 48? No.
	#
	# Let's look at the bytes: b0, b1, b2, b3, b4, b5, b6, b7.
	# We need S = b0+b1+b2+b3+b4+b5+b6+b7.
	#
	# Step A: Multiply 64-bit qwords by 0x0101... We can simulate 64-bit multiply
	# by multiplying high and low 32-bit halves?
	# Actually, `vpmaddubsw` handles pairs of bytes (before, before*after).
	#
	# Better approach for bytes:
	# x is bytes: b0..b7.
	# Pack them into 16-bit sums?
	# We can use `vpsadbw` (Sum of Absolute Differences) against 0.
	# vpsadbw sums 8 bytes at a time into a 64-bit vector element (only summing 8 bytes).
	# Our YMM holds 32 bytes. vpsadbw splits YMM into 4 64-bit blocks of 8 bytes.
	# Then it sums absolute differences with 0. Since values are positive, this is just popcount sum per 64-bit lane!
	#
	# Optimization: vpsadbw %ymm_zero, %ymm_x, %ymm_y
	# %ymm_y will contain 4 64-bit integers.
	# Each 64-bit integer is the sum of the 8 bytes in the corresponding 8-byte group of %ymm_x.
	# Since each byte in %ymm_x is the population count of one nibble group (0-15),
	# summing 8 bytes gives exactly the total population count of the original 64-bit qword!
	# This is extremely efficient!
	
	vpxor	%ymm2, %ymm2, %ymm2   # Zero vector
	vpsadbw	%ymm2, %ymm0, %ymm0   # Sum bytes of low 4 qwords
	vpsadbw	%ymm2, %ymm1, %ymm1   # Sum bytes of high 4 qwords
	
	# Now %ymm0 has the popcounts of the low 4 inputs in their respective qwords.
	# %ymm1 has the popcounts of the high 4 inputs.
	
	# Store to output
	vmovdqu	%ymm0, (%rdx)
	vmovdqu	%ymm1, 32(%rdx)
	
	# Update pointers and counters
	addq	$64, %rsi
	addq	$64, %rdx
	subq	$8, %rdi
	
	# Loop
	cmpq	$8, %rdi
	jge	.Lloop_avx2

.Ltail:
	# Handle remaining elements (0 to 7)
	# If n == 0, return
	cmpq	$0, %rdi
	je	.Ldone
	
.Lloop_tail:
	movq	(%rsi), %rax      # Load a[i]
	
	# Scalar SWAR Popcount
	movq	%rax, %rcx
	andq	$0x5555555555555555, %rcx
	shrq	$1, %rax
	andq	$0x5555555555555555, %rax
	addq	%rcx, %rax        # rax = pairs
	
	movq	%rax, %rcx
	andq	$0x3333333333333333, %rcx
	shrq	$2, %rax
	andq	$0x3333333333333333, %rax
	addq	%rcx, %rax        # rax = nibbles
	
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax        # rax = nibbles sum
	andq	$0x0f0f0f0f0f0f0f0f, %rax
	
	imulq	$0x0101010101010101, %rax, %rax
	shrq	$56, %rax
	
	movq	%rax, (%rdx)      # counts[i] = rax
	
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop_tail

.Ldone:
	vzeroupper
	ret

	.section .rodata
	.align 32
.LC0:
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
	.quad	0x5555555555555555
.LC1:
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
	.quad	0x3333333333333333
.LC2:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
.LC3:
	.quad	0x0101010101010101
	.quad	0x0101010101010101
	.quad	0x0101010101010101
	.quad	0x0101010101010101

	.section .note.GNU-stack,"",@progbits
