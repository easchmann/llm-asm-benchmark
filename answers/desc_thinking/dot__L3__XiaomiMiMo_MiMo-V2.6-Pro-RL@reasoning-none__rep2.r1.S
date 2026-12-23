	.text
	.globl dot
	.type dot, @function
dot:
	# n is %rdi, x is %rsi, y is %rdx
	vxorpd %ymm9, %ymm9, %ymm9   # accumulators (4-lane)
	vxorpd %ymm10, %ymm10, %ymm10
	vxorpd %ymm11, %ymm11, %ymm11   # 2-lane accumulator
	vxorpd %ymm12, %ymm12, %ymm12   # scalar accumulator (low 64 bits used)

	mov %rdi, %rcx               # remaining count
	cmp $8, %rcx
	jb .L_tail2

.L_unroll8:
	vmovupd (%rsi), %ymm0
	vmovupd 32(%rsi), %ymm1
	vmovupd (%rdx), %ymm2
	vmovupd 32(%rdx), %ymm3
	vmulpd %ymm0, %ymm2, %ymm4
	vmulpd %ymm1, %ymm3, %ymm5
	vaddpd %ymm4, %ymm9, %ymm9
	vaddpd %ymm5, %ymm10, %ymm10

	add $64, %rsi
	add $64, %rdx
	sub $8, %rcx
	cmp $8, %rcx
	jae .L_unroll8

.L_tail2:
	cmp $4, %rcx
	jb .L_tail1
	vmovupd (%rsi), %ymm0
	vmovupd (%rdx), %ymm2
	vmulpd %ymm0, %ymm2, %ymm4
	vaddpd %ymm4, %ymm9, %ymm9
	add $32, %rsi
	add $32, %rdx
	sub $4, %rcx

.L_tail1:
	cmp $2, %rcx
	jb .L_tail_mid
	vmovupd (%rsi), %xmm0
	vmovupd (%rdx), %xmm2
	vmulpd %xmm0, %xmm2, %xmm4
	vaddpd %xmm4, %xmm11, %xmm11
	add $16, %rsi
	add $16, %rdx
	sub $2, %rcx

.L_tail_mid:
	test %rcx, %rcx
	jz .L_fold
	vmovsd (%rsi), %xmm0
	vmovsd (%rdx), %xmm2
	vmulsd %xmm0, %xmm2, %xmm4
	vaddsd %xmm4, %xmm12, %xmm12     # final lane (scalar tail)

.L_fold:
	# merge accumulators
	vaddpd %ymm10, %ymm9, %ymm9
	vaddpd %ymm11, %ymm9, %ymm9
	vextractf128 $1, %ymm9, %xmm1
	vaddpd %xmm1, %xmm9, %xmm9
	vaddsd %xmm12, %xmm9, %xmm9

	vhaddpd %xmm9, %xmm9, %xmm9
	vextractf128 $0, %ymm9, %xmm0
	vzeroupper
	ret
	.size dot, .-dot
