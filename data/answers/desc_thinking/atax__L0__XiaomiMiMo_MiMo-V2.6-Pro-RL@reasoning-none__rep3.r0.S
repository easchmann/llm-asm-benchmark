	.text
	.globl	atax
	.type	atax, @function
atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# Zero y
	movq	%rsi, %rax
	shrq	$2, %rax
	xorl	%r10d, %r10d
	vpxor	%ymm0, %ymm0, %ymm0

0:
	testq	%rax, %rax
	jz	1f
	vmovupd	%ymm0, (%r8, %r10, 8)
	addq	$4, %r10
	decq	%rax
	jmp	0b
1:
	movq	%rsi, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	9f
2:
	decq	%rax
	movq	$0, (%r8, %r10, 8)
	incq	%r10
	testq	%rax, %rax
	jnz	2b
9:
	# Main loop
	xorl	%r10d, %r10d
10:
	cmpq	%rdi, %r10
	jge	99f

	# tmp[i] = A[i,:] * x[:]
	xorl	%r11d, %r11d
	movq	%rsi, %rax
	shrq	$4, %rax
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3
20:
	testq	%rax, %rax
	jz	21f
	vmovupd	0(%rdx, %r11, 8), %ymm4
	vmovupd	32(%rdx, %r11, 8), %ymm5
	vmovupd	64(%rdx, %r11, 8), %ymm6
	vmovupd	96(%rdx, %r11, 8), %ymm7

	vmovupd	0(%rcx, %r11, 8), %ymm8
	vmovupd	32(%rcx, %r11, 8), %ymm9
	vmovupd	64(%rcx, %r11, 8), %ymm10
	vmovupd	96(%rcx, %r11, 8), %ymm11

	vmulpd	%ymm8, %ymm4, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm9, %ymm5, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm10, %ymm6, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	%ymm11, %ymm7, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3

	addq	$16, %r11
	decq	%rax
	jmp	20b

21:
	movq	%rsi, %rax
	shrq	$2, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	22f
30:
	vmovupd	(%rdx, %r11, 8), %ymm4
	vmovupd	(%rcx, %r11, 8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$4, %r11
	decq	%rax
	jnz	30b

22:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%rsi, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	35f
40:
	vmovsd	(%rdx, %r11, 8), %xmm1
	vmulsd	(%rcx, %r11, 8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	decq	%rax
	jnz	40b

35:
	vmovsd	%xmm0, (%r9, %r10, 8)

	# y += A[i,:] * tmp[i]
	vbroadcastsd	%xmm0, %ymm0
	xorl	%r11d, %r11d
	movq	%rsi, %rax
	shrq	$5, %rax
	testq	%rax, %rax
	jz	50f
51:
	vmovupd	0(%rdx, %r11, 8), %ymm1
	vmovupd	32(%rdx, %r11, 8), %ymm2
	vmovupd	64(%rdx, %r11, 8), %ymm3
	vmovupd	96(%rdx, %r11, 8), %ymm4
	vmovupd	128(%rdx, %r11, 8), %ymm5
	vmovupd	160(%rdx, %r11, 8), %ymm6
	vmovupd	192(%rdx, %r11, 8), %ymm7
	vmovupd	224(%rdx, %r11, 8), %ymm8

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vmulpd	%ymm0, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm7, %ymm7
	vmulpd	%ymm0, %ymm8, %ymm8

	vaddpd	0(%r8, %r11, 8), %ymm1, %ymm1
	vaddpd	32(%r8, %r11, 8), %ymm2, %ymm2
	vaddpd	64(%r8, %r11, 8), %ymm3, %ymm3
	vaddpd	96(%r8, %r11, 8), %ymm4, %ymm4
	vaddpd	128(%r8, %r11, 8), %ymm5, %ymm5
	vaddpd	160(%r8, %r11, 8), %ymm6, %ymm6
	vaddpd	192(%r8, %r11, 8), %ymm7, %ymm7
	vaddpd	224(%r8, %r11, 8), %ymm8, %ymm8

	vmovupd	%ymm1, 0(%r8, %r11, 8)
	vmovupd	%ymm2, 32(%r8, %r11, 8)
	vmovupd	%ymm3, 64(%r8, %r11, 8)
	vmovupd	%ymm4, 96(%r8, %r11, 8)
	vmovupd	%ymm5, 128(%r8, %r11, 8)
	vmovupd	%ymm6, 160(%r8, %r11, 8)
	vmovupd	%ymm7, 192(%r8, %r11, 8)
	vmovupd	%ymm8, 224(%r8, %r11, 8)

	addq	$32, %r11
	decq	%rax
	jnz	51b

50:
	movq	%rsi, %rax
	shrq	$2, %rax
	andq	$7, %rax
	testq	%rax, %rax
	jz	60f
55:
	vmovupd	(%rdx, %r11, 8), %ymm1
	vmovupd	(%r8, %r11, 8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8, %r11, 8)
	addq	$4, %r11
	decq	%rax
	jnz	55b

60:
	movq	%rsi, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	70f
65:
	vmovsd	(%rdx, %r11, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r8, %r11, 8), %xmm1, %xmm2
	vmovsd	%xmm2, (%r8, %r11, 8)
	incq	%r11
	decq	%rax
	jnz	65b

70:
	incq	%r10
	lea	(%rdx, %rsi, 8), %rdx
	jmp	10b

99:
	vzeroupper
	ret
