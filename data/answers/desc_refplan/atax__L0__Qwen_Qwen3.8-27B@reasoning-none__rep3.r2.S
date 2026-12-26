	.text
	.globl atax
	.type atax, @function
	.size atax, .-atax

atax:
	# System V calling convention (x86-64):
	# rdi = m
	# rsi = n
	# rdx = A (row-major m x n matrix of doubles)
	# rcx = x (array of n doubles)
	# r8  = y (output array of n doubles)
	# r9  = tmp (array of m doubles)

	# r10 = loop counter j
	# r11 = n & -4 (multiple of 4, for vector loop bound)
	# rax = scratch

	movq %rsi, %r11
	andq $-4, %r11          # r11 = n & ~3

	# ---- Zero y[0..n-1] ----
	movq $0, %r10
	movq %r11, %rax
	cmpq %rax, %r10
	jge 1f
2:
	vpxor %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, 0(%r8, %r10, 8)
	addq $4, %r10
	cmpq %r11, %r10
	jl 2b
1:
	movq %rsi, %r10
	cmpq %r11, %r10
	jle 3f
4:
	vxorps %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, 0(%r8, %r10, 8)
	addq $1, %r10
	cmpq %rsi, %r10
	jl 4b
3:

	# ---- Main loop over m rows ----
	testq %rdi, %rdi
	jle 5f

.Lrow:
	# ---- Compute dot = sum_j A[i][j] * x[j] ----
	vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 accumulator

	movq $0, %r10
	cmpq %r11, %r10
	jge 6f
7:
	vmovupd 0(%rdx, %r10, 8), %ymm1
	vmovupd 0(%rcx, %r10, 8), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %r10
	cmpq %r11, %r10
	jl 7b
6:

	# Scalar tail for dot product
	movq %rsi, %r10
	cmpq %r11, %r10
	jle 8f
9:
	vmovsd 0(%rcx, %r10, 8), %xmm3
	vmulsd 0(%rdx, %r10, 8), %xmm3, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	addq $1, %r10
	cmpq %rsi, %r10
	jl 9b
8:

	# Horizontal sum of ymm0: [s0, s1, s2, s3]
	# Move upper 128 bits to xmm1, add to lower 128
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]

	# Add the two 64-bit lanes of xmm0
	# vshufpd $1: result[0]=src[1], result[1]=src[0] (in 128-bit mode)
	vshufpd $1, %xmm0, %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0   # xmm0[0] = (s0+s2)+(s1+s3)

	# Store dot to tmp[i]
	vmovsd %xmm0, 0(%r9)

	# ---- Update y[j] += A[i][j] * dot for all j ----
	vbroadcastsd 0(%r9), %ymm2   # ymm2 = dot in all 4 lanes

	# Vector part
	movq $0, %r10
	cmpq %r11, %r10
	jge 10f
11:
	vmovupd 0(%rdx, %r10, 8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd 0(%r8, %r10, 8), %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, 0(%r8, %r10, 8)
	addq $4, %r10
	cmpq %r11, %r10
	jl 11b
10:

	# Scalar tail for y update
	movq %rsi, %r10
	cmpq %r11, %r10
	jle 12f
13:
	vmovsd 0(%rdx, %r10, 8), %xmm3
	vmulsd %xmm0, %xmm3, %xmm3
	vmovsd 0(%r8, %r10, 8), %xmm4
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, 0(%r8, %r10, 8)
	addq $1, %r10
	cmpq %rsi, %r10
	jl 13b
12:

	# Advance to next row
	movq %rsi, %rax
	shlq $3, %rax              # 8 * n
	addq %rax, %rdx            # rdx += 8*n
	addq $8, %r9               # r9 += 8
	decq %rdi
	jne .Lrow

5:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
