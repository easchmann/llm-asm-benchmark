# double dot(long n, const double *x, const double *y)
# Computes sum of x[i]*y[i] for i in [0, n).
# AT&T syntax, System V AMD64, GNU assembler.
# Vector registers used (ymm0-ymm3) are all caller-saved in the SysV ABI,
# so no callee-save saving is required.

	.text
	.globl dot
	.type  dot, @function
dot:
	# %rdi = n (>= 1), %rsi = x, %rdx = y
	vxorpd %ymm0, %ymm0, %ymm0        # accumulator s = 0 (8 doubles, only lanes used are valid)

	# ---- main loop: 4 doubles per iteration (AVX, unaligned loads) ----
.Lvec_loop:
	cmp  $4, %rdi
	jb   .Ltail

	vmovupd (%rsi), %ymm1             # x[i..i+3]
	vmovupd (%rdx), %ymm2             # y[i..i+3]
	vmulpd  %ymm2, %ymm1, %ymm3       # x[i..i+3] * y[i..i+3]
	vaddpd  %ymm3, %ymm0, %ymm0       # s += product

	add    $32, %rsi
	add    $32, %rdx
	sub    $4, %rdi
	jmp    .Lvec_loop

	# ---- tail: remaining 0..3 elements, scalar (SSE2) ----
.Ltail:
	test  %rdi, %rdi
	je    .Lhoriz_sum
	xor   %eax, %eax
.Lscalar_loop:
	movsd  (%rsi,%rax,8), %xmm1       # x[i]
	mulsd  (%rdx,%rax,8), %xmm1       # x[i] * y[i]
	addsd  %xmm1, %xmm0               # s += product
	inc    %rax
	cmp    %rax, %rdi
	ja     .Lscalar_loop

	# ---- horizontal reduction of the 4 accumulator lanes ----
.Lhoriz_sum:
	vextractf128 $1, %ymm0, %xmm1     # high two lanes
	vaddpd  %xmm1, %xmm0, %xmm0       # lane0 = s0+s2, lane1 = s1+s3
	vhaddpd %xmm0, %xmm0, %xmm0       # lane0 = (s0+s2)+(s1+s3) = total sum

	vzeroupper
	ret
	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
