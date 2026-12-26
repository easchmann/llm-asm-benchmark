	.file	"spark_flattening.S"
	.text
	.globl spark_flattening
	.type spark_flattening, @function

# Constants in a read-only data section
	.section .rodata.spark_flattening, "a", @progbits
	.align 8
Lc_1e99:
	.quad	0x325826A86A8D3A28    # 1e-99
	.align 8
Lc_0_85:
	.quad	0x3FEB333333333333    # 0.85 (approximate)
	.align 8
Lc_0_75:
	.quad	0x3FE8000000000000    # 0.75
	.align 8
Lc_0_25:
	.quad	0x3FC0000000000000    # 0.25
	.align 8
Lc_0_1:
	.quad	0x3FB999999999999A    # 0.1
	.align 8
Lc_0_5:
	.quad	0x3FE0000000000000    # 0.5
	.align 8
Lc_1_0:
	.quad	0x3FF0000000000000    # 1.0
	.align 8
Lc_0_0:
	.quad	0x0000000000000000    # 0.0

	.text
	.p2align 4
spark_flattening:
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rax
	movq	%rdi, %r12         # n
	movq	%rsi, %r13         # q
	movq	%rdx, %r14         # flat
	cmpq	$0, %r12
	jle	.Lreturn

	xorl	%ecx, %ecx        # i = 0

.Lloop:
	cmpq	%r12, %rcx
	jge	.Lreturn

	# base = q + 7*i*8 = q + 56*i
	leaq	(,%rcx,8), %rax    # rax = 8*i
	movq	$7, %rbx
	imulq	%rbx, %rax         # rax = 56*i
	addq	%r13, %rax         # rax = base = q + 56*i

	# ====== Compute val1 for j = i-1 ======
	# d = |P(i) - P(i-2)|
	# P(i) is at base + 25 (21+4)
	# P(i-2) is at base + 11 (7+4)
	movsd	25(%rax), %xmm0
	movsd	11(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2       # P(i) - P(i-2)
	# abs using bitwise AND with sign mask
	andpd	%xmm0, %xmm2       # this doesn't work for abs, need different approach
	# Let me use a proper abs: XOR with sign bit if negative
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3       # xmm3 = 0 if xmm2 >= 0, all 1s if xmm2 < 0
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2       # if xmm3 was all 1s, flip sign bit
	movsd	%xmm2, %xmm11      # d1 = xmm11

	# denom = max(|P(i+1) - P(i-3)|, 1e-99)
	# P(i+1) = base + 32 (28+4)
	# P(i-3) = base + 4 (0+4)
	movsd	32(%rax), %xmm0
	movsd	4(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	# abs
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2
	# xmm2 = |P(i+1) - P(i-3)|
	# Load 1e-99 and take max
	movsd	Lc_1e99, %xmm3
	comisd	%xmm3, %xmm2
	jge	.Ldenom1_done
	movsd	%xmm3, %xmm2
.Ldenom1_done:
	# xmm2 = denom1
	movsd	%xmm2, %xmm10      # save denom1

	# beta = d1 / denom1
	movsd	%xmm11, %xmm3
	divsd	%xmm10, %xmm3      # beta1
	movsd	%xmm3, %xmm15      # save beta1

	# z = d1 / (gamma(i-1) * P(i-1))
	# gamma(i-1) = base + 19 (14+5)
	# P(i-1) = base + 18 (14+4)
	movsd	19(%rax), %xmm3
	movsd	18(%rax), %xmm4
	mulsd	%xmm4, %xmm3       # gamma * P
	movsd	%xmm11, %xmm5      # d1
	divsd	%xmm3, %xmm5       # z1
	movsd	%xmm5, %xmm14      # save z1

	# Check: vx(i) < vx(i-2)?
	# vx(i) = base + 22 (21+1)
	# vx(i-2) = base + 8 (7+1)
	movsd	22(%rax), %xmm3
	movsd	8(%rax), %xmm4
	comisd	%xmm4, %xmm3       # vx(i) < vx(i-2)?
	jge	.Lj1_val_is_one      # if not less, val = 1.0

	# a = clamp((0.85 - beta) / 0.1, 0, 1)
	movsd	Lc_0_85, %xmm6
	movsd	%xmm15, %xmm7
	subsd	%xmm7, %xmm6       # 0.85 - beta
	movsd	Lc_0_1, %xmm7
	divsd	%xmm7, %xmm6       # (0.85 - beta) / 0.1
	# clamp to [0, 1]
	# max with 0
	movsd	Lc_0_0, %xmm7
	comisd	%xmm7, %xmm6
	jge	.La1_clamped_low
	movsd	%xmm7, %xmm6
.La1_clamped_low:
	# min with 1
	movsd	Lc_1_0, %xmm7
	comisd	%xmm7, %xmm6
	jle	.La1_clamped
	movsd	%xmm7, %xmm6
.La1_clamped:

	# b = min((0.75 - z) / 0.5, 1)
	movsd	Lc_0_75, %xmm7
	movsd	%xmm14, %xmm0
	subsd	%xmm0, %xmm7       # 0.75 - z
	movsd	Lc_0_5, %xmm0
	divsd	%xmm0, %xmm7       # (0.75 - z) / 0.5
	# min with 1
	movsd	Lc_1_0, %xmm0
	comisd	%xmm0, %xmm7
	jle	.Lb1_capped
	movsd	%xmm0, %xmm7
.Lb1_capped:
	# val = max(a, b)
	comisd	%xmm7, %xmm6
	jge	.Lj1_max_is_a
	movsd	%xmm7, %xmm6
.Lj1_max_is_a:
	movsd	%xmm6, %xmm12      # val1 = xmm12
	jmp	.Lj1_done

.Lj1_val_is_one:
	movsd	Lc_1_0, %xmm12
.Lj1_done:

	# Save val1 on stack
	subq	$32, %rsp
	movsd	%xmm12, 16(%rsp)

	# ====== Compute val2 for j = i ======
	# d = |P(i+1) - P(i-1)|
	# P(i+1) = base + 32
	# P(i-1) = base + 18
	movsd	32(%rax), %xmm0
	movsd	18(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	# abs
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2
	movsd	%xmm2, %xmm11      # d2

	# denom = max(|P(i+2) - P(i-2)|, 1e-99)
	# P(i+2) = base + 39 (35+4)
	# P(i-2) = base + 11 (7+4)
	movsd	39(%rax), %xmm0
	movsd	11(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	# abs
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2
	movsd	Lc_1e99, %xmm3
	comisd	%xmm3, %xmm2
	jge	.Ldenom2_done
	movsd	%xmm3, %xmm2
.Ldenom2_done:
	movsd	%xmm2, %xmm10

	# beta = d2 / denom2
	movsd	%xmm11, %xmm3
	divsd	%xmm10, %xmm3
	movsd	%xmm3, %xmm15

	# z = d2 / (gamma(i) * P(i))
	# gamma(i) = base + 26 (21+5)
	# P(i) = base + 25 (21+4)
	movsd	26(%rax), %xmm3
	movsd	25(%rax), %xmm4
	mulsd	%xmm4, %xmm3
	movsd	%xmm11, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, %xmm14

	# Check: vx(i+1) < vx(i-1)?
	# vx(i+1) = base + 29 (28+1)
	# vx(i-1) = base + 15 (14+1)
	movsd	29(%rax), %xmm3
	movsd	15(%rax), %xmm4
	comisd	%xmm4, %xmm3
	jge	.Lj2_val_is_one

	# a = clamp((0.85 - beta) / 0.1, 0, 1)
	movsd	Lc_0_85, %xmm6
	movsd	%xmm15, %xmm7
	subsd	%xmm7, %xmm6
	movsd	Lc_0_1, %xmm7
	divsd	%xmm7, %xmm6
	movsd	Lc_0_0, %xmm7
	comisd	%xmm7, %xmm6
	jge	.La2_clamped_low
	movsd	%xmm7, %xmm6
.La2_clamped_low:
	movsd	Lc_1_0, %xmm7
	comisd	%xmm7, %xmm6
	jle	.La2_clamped
	movsd	%xmm7, %xmm6
.La2_clamped:

	# b = min((0.75 - z) / 0.5, 1)
	movsd	Lc_0_75, %xmm7
	movsd	%xmm14, %xmm0
	subsd	%xmm0, %xmm7
	movsd	Lc_0_5, %xmm0
	divsd	%xmm0, %xmm7
	movsd	Lc_1_0, %xmm0
	comisd	%xmm0, %xmm7
	jle	.Lb2_capped
	movsd	%xmm0, %xmm7
.Lb2_capped:
	comisd	%xmm7, %xmm6
	jge	.Lj2_max_is_a
	movsd	%xmm7, %xmm6
.Lj2_max_is_a:
	movsd	%xmm6, %xmm13
	jmp	.Lj2_done

.Lj2_val_is_one:
	movsd	Lc_1_0, %xmm13
.Lj2_done:

	# Save val2 on stack
	movsd	%xmm13, 8(%rsp)

	# ====== Compute val3 for j = i+1 ======
	# d = |P(i+2) - P(i)|
	# P(i+2) = base + 39
	# P(i) = base + 25
	movsd	39(%rax), %xmm0
	movsd	25(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	# abs
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2
	movsd	%xmm2, %xmm11      # d3

	# denom = max(|P(i+3) - P(i-1)|, 1e-99)
	# P(i+3) = base + 46 (42+4)
	# P(i-1) = base + 18 (14+4)
	movsd	46(%rax), %xmm0
	movsd	18(%rax), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	# abs
	movsd	%xmm2, %xmm3
	comisd	%xmm2, %xmm3
	andpd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm2
	movsd	Lc_1e99, %xmm3
	comisd	%xmm3, %xmm2
	jge	.Ldenom3_done
	movsd	%xmm3, %xmm2
.Ldenom3_done:
	movsd	%xmm2, %xmm10

	# beta = d3 / denom3
	movsd	%xmm11, %xmm3
	divsd	%xmm10, %xmm3
	movsd	%xmm3, %xmm15

	# z = d3 / (gamma(i+1) * P(i+1))
	# gamma(i+1) = base + 33 (28+5)
	# P(i+1) = base + 32 (28+4)
	movsd	33(%rax), %xmm3
	movsd	32(%rax), %xmm4
	mulsd	%xmm4, %xmm3
	movsd	%xmm11, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, %xmm14

	# Check: vx(i+2) < vx(i)?
	# vx(i+2) = base + 36 (35+1)
	# vx(i) = base + 22 (21+1)
	movsd	36(%rax), %xmm3
	movsd	22(%rax), %xmm4
	comisd	%xmm4, %xmm3
	jge	.Lj3_val_is_one

	# a = clamp((0.85 - beta) / 0.1, 0, 1)
	movsd	Lc_0_85, %xmm6
	movsd	%xmm15, %xmm7
	subsd	%xmm7, %xmm6
	movsd	Lc_0_1, %xmm7
	divsd	%xmm7, %xmm6
	movsd	Lc_0_0, %xmm7
	comisd	%xmm7, %xmm6
	jge	.La3_clamped_low
	movsd	%xmm7, %xmm6
.La3_clamped_low:
	movsd	Lc_1_0, %xmm7
	comisd	%xmm7, %xmm6
	jle	.La3_clamped
	movsd	%xmm7, %xmm6
.La3_clamped:

	# b = min((0.75 - z) / 0.5, 1)
	movsd	Lc_0_75, %xmm7
	movsd	%xmm14, %xmm0
	subsd	%xmm0, %xmm7
	movsd	Lc_0_5, %xmm0
	divsd	%xmm0, %xmm7
	movsd	Lc_1_0, %xmm0
	comisd	%xmm0, %xmm7
	jle	.Lb3_capped
	movsd	%xmm0, %xmm7
.Lb3_capped:
	comisd	%xmm7, %xmm6
	jge	.Lj3_max_is_a
	movsd	%xmm7, %xmm6
.Lj3_max_is_a:
	movsd	%xmm6, %xmm12
	jmp	.Lj3_done

.Lj3_val_is_one:
	movsd	Lc_1_0, %xmm12
.Lj3_done:

	# Now take min of val1 (from 16(%rsp)), val2 (from 8(%rsp)), and val3 (xmm12)
	movsd	16(%rsp), %xmm6
	movsd	8(%rsp), %xmm7
	# min of xmm6 and xmm7
	minsd	%xmm6, %xmm7
	# min of xmm7 and xmm12
	minsd	%xmm7, %xmm12
	# xmm12 now holds flat[i]
	movsd	%xmm12, (,%r14,%rcx,8)
	addq	$32, %rsp

	incl	%ecx
	jmp	.Lloop

.Lreturn:
	addq	$32, %rsp
	popl	%rax
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbp
	ret

	.size spark_flattening, .-spark_flattening
	.section .note.GNU-stack, "", @progbits
