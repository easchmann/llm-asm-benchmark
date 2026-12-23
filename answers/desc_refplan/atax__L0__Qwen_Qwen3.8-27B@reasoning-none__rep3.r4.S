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
	# rax = row stride = 8*n

	movq %rsi, %r11
	andq $-4, %r11          # r11 = n & ~3
	movq %rsi, %rax
	shlq $3, %rax           # rax = 8*n (row stride)

	# ---- Zero y[0..n-1] ----
	vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (4 zeros)
	movq $0, %r10
	cmpq %r11, %r10
	jge .Lzero_y_tail
.Lzero_y_vec:
	vmovupd %ymm0, 0(%r8, %r10, 8)
	addq $4, %r10
	cmpq %r11, %r10
	jl .Lzero_y_vec
.Lzero_y_tail:
	cmpq %rsi, %r10
	jge .Lmain_loop_start
.Lzero_y_scalar:
	vxorpd %xmm0, %xmm0, %xmm0   # xmm0 = 0.0
	vmovsd %xmm0, 0(%r8, %r10, 8)
	addq $1, %r10
	cmpq %rsi, %r10
	jl .Lzero_y_scalar
.Lmain_loop_start:

	# ---- Main loop over m rows ----
	testq %rdi, %rdi
	jle .Ldone

.Lrow:
	# ---- Compute dot = sum_j A[i][j] * x[j] ----
	vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 accumulator

	movq $0, %r10
	cmpq %r11, %r10
	jge .Ldot_scalar
.Ldot_vec:
	vmovupd 0(%rdx, %r10, 8), %ymm1
	vmovupd 0(%rcx, %r10, 8), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %r10
	cmpq %r11, %r10
	jl .Ldot_vec
.Ldot_scalar:
	cmpq %rsi, %r10
	jge .Ldot_reduce
.Ldot_scalar_loop:
	vmovsd 0(%rcx, %r10, 8), %xmm3
	vmulsd 0(%rdx, %r10, 8), %xmm3, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0
	addq $1, %r10
	cmpq %rsi, %r10
	jl .Ldot_scalar_loop
.Ldot_reduce:

	# Horizontal sum of ymm0: [s0, s1, s2, s3]
	# Move upper 128 bits to xmm1, add to lower 128
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = [s0+s2, s1+s3]

	# Add the two 64-bit lanes of xmm0
	# Use shufpd to duplicate the upper 64-bit lane
	vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [s1+s3, s1+s3]
	vaddsd %xmm1, %xmm0, %xmm0     # xmm0[0] = (s0+s2) + (s1+s3)

	# Store dot to tmp[i]
	vmovsd %xmm0, 0(%r9)

	# ---- Update y[j] += A[i][j] * dot for all j ----
	vbroadcastsd 0(%r9), %ymm2   # ymm2 = dot in all 4 lanes

	# Vector part
	movq $0, %r10
	cmpq %r11, %r10
	jge .Ly_update_scalar
.Ly_update_vec:
	vmovupd 0(%rdx, %r10, 8), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd 0(%r8, %r10, 8), %ymm4
	vaddpd %ymm3, %ymm4, %ymm4
	vmovupd %ymm4, 0(%r8, %r10, 8)
	addq $4, %r10
	cmpq %r11, %r10
	jl .Ly_update_vec
.Ly_update_scalar:
	cmpq %rsi, %r10
	jge .Ladvance_row
.Ly_update_scalar_loop:
	vmovsd 0(%rdx, %r10, 8), %xmm3
	vmulsd %xmm0, %xmm3, %xmm3
	vmovsd 0(%r8, %r10, 8), %xmm4
	vaddsd %xmm3, %xmm4, %xmm4
	vmovsd %xmm4, 0(%r8, %r10, 8)
	addq $1, %r10
	cmpq %rsi, %r10
	jl .Ly_update_scalar_loop
.Ladvance_row:

	# Advance to next row
	addq %rax, %rdx            # rdx += 8*n
	addq $8, %r9               # r9 += 8
	decq %rdi
	jne .Lrow

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
