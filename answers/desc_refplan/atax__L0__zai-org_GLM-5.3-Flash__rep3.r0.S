# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
# AVX (256-bit, 4 doubles per vector), no AVX-512, no calls.

	.text
	.globl atax
	.type atax, @function
atax:
	# r11 = n rounded down to a multiple of 4 (end of vector part)
	mov     r11, rsi
	and     r11, -4

	# ---- Clear y (initial contents undefined) ----
	xor     r10d, r10d
	vxorpd  ymm0, ymm0, ymm0
.Lzero_y_vec:
	cmp     r10, r11
	jae     .Lzero_y_tail
	vmovupd [r8 + r10*8], ymm0
	add     r10, 4
	jmp     .Lzero_y_vec
.Lzero_y_tail:
	cmp     r10, rsi
	jae     .Lzero_y_done
	vmovsd  [r8 + r10*8], xmm0
	inc     r10
	jmp     .Lzero_y_tail
.Lzero_y_done:

	# ---- Row loop: rdx = A + 8*n*i, r9 = tmp + i, rdi = rows remaining ----
.Lrow_loop:
	# ---- Dot product s = sum_j A[i][j] * x[j] ----
	vxorpd  ymm0, ymm0, ymm0        # four-lane accumulator
	xor     r10d, r10d              # j = 0
.Ldot_vec:
	cmp     r10, r11
	jae     .Ldot_reduce
	vmovupd ymm1, [rdx + r10*8]     # A[i][j..j+3]
	vmovupd ymm2, [rcx + r10*8]     # x[j..j+3]
	vmulpd  ymm1, ymm1, ymm2
	vaddpd  ymm0, ymm0, ymm1
	add     r10, 4
	jmp     .Ldot_vec
.Ldot_reduce:
	# reduce the four lanes: [a0 a1 a2 a3] -> a0+a1+a2+a3
	vextractf128 xmm1, ymm0, 1      # xmm1 = [a2 a3]
	vaddpd  xmm0, xmm0, xmm1        # xmm0 = [a0+a2, a1+a3]
	vunpckhpd xmm1, xmm0, xmm0      # xmm1 low lane = a1+a3
	vaddsd  xmm0, xmm0, xmm1        # xmm0 low lane = total sum
.Ldot_tail:
	cmp     r10, rsi
	jae     .Ldot_done
	vmovsd  xmm1, [rdx + r10*8]     # A[i][j]
	vmulsd  xmm1, xmm1, [rcx + r10*8]
	vaddsd  xmm0, xmm0, xmm1
	inc     r10
	jmp     .Ldot_tail
.Ldot_done:
	vmovsd  [r9], xmm0              # tmp[i] = s

	# ---- y[j] += A[i][j] * s ----
	vbroadcastsd ymm4, [r9]         # broadcast s to all four lanes
	xor     r10d, r10d
.Lup_vec:
	cmp     r10, r11
	jae     .Lup_tail
	vmovupd ymm1, [rdx + r10*8]     # A[i][j..j+3]
	vmulpd  ymm1, ymm1, ymm4
	vaddpd  ymm2, ymm1, [r8 + r10*8]
	vmovupd [r8 + r10*8], ymm2
	add     r10, 4
	jmp     .Lup_vec
.Lup_tail:
	cmp     r10, rsi
	jae     .Lrow_end
	vmovsd  xmm1, [rdx + r10*8]     # A[i][j]
	vmulsd  xmm1, xmm1, xmm4        # * s
	vaddsd  xmm1, xmm1, [r8 + r10*8]
	vmovsd  [r8 + r10*8], xmm1
	inc     r10
	jmp     .Lup_tail
.Lrow_end:
	lea     rdx, [rdx + rsi*8]      # advance to next row of A
	add     r9, 8                   # advance tmp pointer
	dec     rdi
	jne     .Lrow_loop

	vzeroupper
	ret
	.size atax, .-atax
