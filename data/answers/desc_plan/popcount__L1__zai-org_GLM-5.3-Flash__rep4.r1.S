# popcount --- for each 64-bit element of a[], store the number of set bits
# into counts[].
#
#   void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64:  n in %rdi, a in %rsi, counts in %rdx.
# AVX2 only (no AVX-512), no calls, no callee-saved registers clobbered.
#
# Core: adder-based (SWAR) popcount per 64-bit lane, then vpsadbw against
# zero to turn 8 per-byte counters into one per-qword total.

	.text
	.globl	popcount
	.type	popcount, @function
	.p2align 4
popcount:
	# %r8 = number of elements processed by the 4-wide main loop
	# %edi = n & 3  (leftover element count for the tail, 0..3)
	movq	%rdi, %r8
	andq	$-4, %r8
	andl	$3, %edi

	# --- constants (all caller-saved regs / volatile ymm) ---------------
	# ymm5 = 0x5555555555555555 per qword (SWAR step 1)
	movabsq	$0x5555555555555555, %rax
	vmovq	%rax, %xmm5
	vpbroadcastq	%xmm5, %ymm5
	# ymm6 = 0x3333333333333333 per qword (SWAR step 2)
	movabsq	$0x3333333333333333, %rcx
	vmovq	%rcx, %xmm6
	vpbroadcastq	%xmm6, %ymm6
	# ymm7 = 0x0f0f0f0f0f0f0f0f per qword (SWAR step 3)
	movabsq	$0x0f0f0f0f0f0f0f0f, %rax
	vmovq	%rax, %xmm7
	vpbroadcastq	%xmm7, %ymm7
	# ymm0 = zero (partner of vpsadbw)
	vpxor	%ymm0, %ymm0, %ymm0

	testq	%r8, %r8
	jz	.Ltail			# n < 4: main loop never runs

.Lloop:
	vmovdqu	(%rsi), %ymm1		# 4 unsigned longs

	# x = x - ((x >> 1) & K55):  2-bit fields hold counts 0..2
	vpsrlq	$1, %ymm1, %ymm2
	vpand	%ymm5, %ymm2, %ymm2
	vpsubq	%ymm2, %ymm1, %ymm1

	# x = (x & K33) + ((x >> 2) & K33):  4-bit fields hold counts 0..4
	vpand	%ymm6, %ymm1, %ymm2
	vpsrlq	$2, %ymm1, %ymm1
	vpand	%ymm6, %ymm1, %ymm1
	vpaddq	%ymm2, %ymm1, %ymm1

	# x = (x + (x >> 4)) & K0f:  8-bit fields hold counts 0..8
	vpsrlq	$4, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1
	vpand	%ymm7, %ymm1, %ymm1

	# sum the 8 per-byte counters of each qword -> per-qword popcount
	vpsadbw	%ymm0, %ymm1, %ymm1

	vmovdqu	%ymm1, (%rdx)		# all 4 counts slots are valid here
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	jne	.Lloop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone			# n divisible by 4: nothing left

	# vpmaskmovq uses the MOST SIGNIFICANT BIT of each 64-bit lane.
	# Build a vector whose first k lanes are all-ones and the rest zero:
	#   k=1: [-1, 0, 0, 0];  k=2: [-1, -1, 0, 0];  k=3: [-1, -1, -1, 0]
	movq	$-1, %rax
	vmovq	%rax, %xmm3		# ymm3 = [-1, 0, 0, 0]   (k = 1)
	cmpl	$2, %edi
	jb	.Lhave_mask		# k == 1: done
	cmpl	$2, %edi
	je	.Lm2
	vpermq	$0x40, %ymm3, %ymm3	# k == 3: [q0,q0,q0,q1] = [-1,-1,-1,0]
	jmp	.Lhave_mask
.Lm2:
	vpermq	$0xF0, %ymm3, %ymm3	# k == 2: [q0,q0,q1,q1] = [-1,-1,0,0]
.Lhave_mask:
	vpmaskmovq	(%rsi), %ymm3, %ymm1	# load only first k qwords

	# --- same SWAR popcount as the main loop (ymm3 = mask, untouched) ---
	vpsrlq	$1, %ymm1, %ymm2
	vpand	%ymm5, %ymm2, %ymm2
	vpsubq	%ymm2, %ymm1, %ymm1
	vpand	%ymm6, %ymm1, %ymm2
	vpsrlq	$2, %ymm1, %ymm1
	vpand	%ymm6, %ymm1, %ymm1
	vpaddq	%ymm2, %ymm1, %ymm1
	vpsrlq	$4, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1
	vpand	%ymm7, %ymm1, %ymm1
	vpsadbw	%ymm0, %ymm1, %ymm1

	vpmaskmovq	%ymm1, %ymm3, (%rdx)	# store only first k qwords

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount
