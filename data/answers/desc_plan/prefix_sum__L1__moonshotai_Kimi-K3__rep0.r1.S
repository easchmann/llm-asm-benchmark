	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n (>= 1), rsi = a, rdx = out
# Clobbers only caller-saved registers; no calls, no stack frame.

prefix_sum:
	movq	%rdi, %rax
	shrq	$2, %rax			# rax = n / 4   (vector-loop trip count)
	movq	%rdi, %rcx
	andq	$3, %rcx			# rcx = n % 4   (scalar-tail trip count)

	vpxor	%ymm2, %ymm2, %ymm2		# ymm2 = running total broadcast (starts at 0)
	vpxor	%ymm3, %ymm3, %ymm3		# ymm3 = constant zero for the blend

	testq	%rax, %rax
	jz	.Ltail_setup

	.p2align 4
.Lvec_loop:
	vmovdqu	(%rsi), %ymm0			# ymm0 = [a0, a1, a2, a3]

	# Stage 1: inclusive scan inside each 128-bit half
	vpslldq	$8, %ymm0, %ymm1		# ymm1 = [0, a0, 0, a2]
	vpaddq	%ymm1, %ymm0, %ymm0		# ymm0 = [a0, a0+a1, a2, a2+a3]

	# Stage 2: carry the low half's total into the high half
	vpermq	$0x55, %ymm0, %ymm1		# ymm1 = broadcast of lane 1 (a0+a1)
	# AT&T order: $imm, src2, src1, dst  ->  Intel: vpblendd dst, src1, src2, imm
	# imm bits select src2 when set: high 4 dwords <- ymm1, low 4 dwords <- ymm3(0)
	vpblendd $0xF0, %ymm1, %ymm3, %ymm1	# ymm1 = [0, 0, a0+a1, a0+a1]
	vpaddq	%ymm1, %ymm0, %ymm0		# ymm0 = full 4-lane inclusive scan

	# Add the broadcast running total and store
	vpaddq	%ymm2, %ymm0, %ymm0		# lanes are now out[i..i+3]
	vmovdqu	%ymm0, (%rdx)

	# New carry = broadcast of lane 3 (the newest total)
	vpermq	$0xFF, %ymm0, %ymm2

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rax
	jnz	.Lvec_loop

.Ltail_setup:
	vmovq	%xmm2, %r8			# scalar total (all lanes equal; 0 if no blocks)
	testq	%rcx, %rcx
	jz	.Ldone

	.p2align 4
.Ltail_loop:
	movq	(%rsi), %r9
	addq	%r9, %r8
	movq	%r8, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
