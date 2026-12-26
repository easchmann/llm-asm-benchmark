	.text
	.globl	atax
	.type	atax, @function
atax:
	# Arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	# Use only caller-saved registers
	movq    r12, rsi              # r12 = n
	movq    r13, rsi
	shlq    r13, $3               # r13 = 8*n
	movq    r11, rsi
	andq    r11, $-4              # r11 = n & ~3

	# --- Clear y[0..n-1] ---
	vxorpd  ymm0, ymm0, ymm0
	movq    r10, $0
1:  cmpq    r10, r11
	je      2f
	vmovupd ymm0, (r8, r10, 8)
	addq    r10, $4
	jmp     1b
2:  cmpq    r10, r12
	je      3f
	vmovsd  xmm0, (r8, r10, 8)
	addq    r10, $1
	jmp     2b
3:

	# --- Main loop over m rows ---
	# rdx = A (current row pointer), r9 = tmp (current tmp[i])
4:  testq   rdi, rdi
	je      10f

	# --- Dot product: s = sum_j A[i][j] * x[j] ---
	vxorpd  ymm0, ymm0, ymm0
	movq    r10, $0
5:  cmpq    r10, r11
	je      6f
	vmovupd ymm1, (rdx, r10, 8)
	vmovupd ymm2, (rcx, r10, 8)
	vmulpd  ymm1, ymm1, ymm2
	vaddpd  ymm0, ymm0, ymm1
	addq    r10, $4
	jmp     5b
6:
	# Reduce ymm0 (4 doubles) to scalar in xmm0
	vextractf128 xmm1, ymm0, 1
	vaddpd     xmm0, xmm0, xmm1
	vshufpd    xmm1, xmm0, xmm0, 1
	vaddsd     xmm0, xmm0, xmm1

	# Scalar remainder
	cmpq    r10, r12
	je      7f
8:  vmovsd  xmm1, (rdx, r10, 8)
	vmovsd  xmm2, (rcx, r10, 8)
	vmulpd  xmm1, xmm1, xmm2
	vaddsd  xmm0, xmm0, xmm1
	addq    r10, $1
	cmpq    r10, r12
	jne     8b
7:

	# Store s to tmp[i]
	vmovsd  (r9), xmm0

	# --- Update y[j] += A[i][j] * s ---
	vbroadcastsd ymm1, (r9)
	movq    r10, $0
9:  cmpq    r10, r11
	je      11f
	vmovupd ymm2, (rdx, r10, 8)
	vmulpd  ymm2, ymm2, ymm1
	vaddpd  ymm2, ymm2, (r8, r10, 8)
	vmovupd (r8, r10, 8), ymm2
	addq    r10, $4
	jmp     9b
11: cmpq    r10, r12
	je      12f
	vmovupd xmm1, (rdx, r10, 8)
	vmulpd  xmm1, xmm1, xmm0
	vaddpd  xmm1, xmm1, (r8, r10, 8)
	vmovupd (r8, r10, 8), xmm1
	addq    r10, $1
	jmp     11b
12:

	# Advance
	addq    rdx, r13
	addq    r9, $8
	decq    rdi
	jmp     4b

10: vzeroupper
	ret
	.size	atax, .-atax
