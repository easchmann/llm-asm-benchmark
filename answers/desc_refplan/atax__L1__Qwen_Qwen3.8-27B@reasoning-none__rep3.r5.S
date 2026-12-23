	.text
	.globl atax
	.type atax, @function

atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# Pre-compute vector limit: r11 = n & -4
	movq    rsi, r11
	andq    $-4, r11

	# --- Clear y[0..n-1] ---
	vpxor   ymm0, ymm0, ymm0

	# Clear vector part (4 at a time)
	movq    r11, rax                      # rax = number of doubles to clear in vector part
	shrq    rax, 2                        # rax = number of 4-double chunks
	movq    $0, r10                       # r10 = element index
	.Lclear_vec_loop:
	testq   rax, rax
	jle     .Lclear_scl_start
	vmovupd (r8, r10, 8), ymm0
	addq    $4, r10
	decq    rax
	jmp     .Lclear_vec_loop
	.Lclear_scl_start:
	# Clear scalar part (one at a time)
	cmpq    r10, rsi
	je      .Lrow_start
	vxorpd  xmm0, xmm0, xmm0
	.Lclear_scl_loop:
	cmpq    r10, rsi
	je      .Lrow_start
	vmovsd  (r8, r10, 8), xmm0
	incl    r10d
	jmp     .Lclear_scl_loop

	.Lrow_start:
	testq   rdi, rdi
	jle     .Ldone

	# rdx = A pointer (row i), r9 = tmp[i] pointer
	# rdi = remaining rows
	.Lrow_loop:
	# --- Dot product: s = sum_j A[i][j]*x[j] ---
	vpxor   ymm0, ymm0, ymm0
	xorl    r10d, r10d                    # r10 = j

	# Vector part of dot product
	movq    r11, rax                      # number of doubles in vector part
	shrq    rax, 2                        # number of 4-double chunks
	.Ldot_vec_loop:
	testq   rax, rax
	jle     .Ldot_scl_start
	vmovupd ymm1, (rdx, r10, 8)
	vmovupd ymm2, (rcx, r10, 8)
	vmulpd  ymm1, ymm1, ymm2
	vaddpd  ymm0, ymm0, ymm1
	addq    $4, r10
	decq    rax
	jmp     .Ldot_vec_loop
	.Ldot_scl_start:
	# Sum the four lanes of ymm0 into xmm3
	vextractf128 xmm1, ymm0, 1
	vextractf128 xmm2, ymm0, 0
	vaddpd   xmm1, xmm1, xmm2
	vunpcklpd xmm2, xmm1, xmm1
	vaddpd   xmm1, xmm1, xmm2
	vmovsd   xmm3, xmm1

	# Scalar part of dot product
	cmpq    r10, rsi
	je      .Lstore_tmp
	.Ldot_scl_loop:
	cmpq    r10, rsi
	je      .Lstore_tmp
	vmulsd  xmm1, (rdx, r10, 8), (rcx, r10, 8)
	vaddsd  xmm3, xmm3, xmm1
	incl    r10d
	jmp     .Ldot_scl_loop

	.Lstore_tmp:
	vmovsd  (r9), xmm3

	# --- Update y[j] += A[i][j] * s ---
	# Broadcast s to all 4 lanes of ymm0
	vbroadcastsd ymm0, (r9)
	xorl    r10d, r10d                    # r10 = j

	# Vector update (4 at a time)
	movq    r11, rax                      # number of doubles in vector part
	shrq    rax, 2                        # number of 4-double chunks
	.Lupdate_vec_loop:
	testq   rax, rax
	jle     .Lupdate_scl_start
	vmovupd ymm1, (rdx, r10, 8)
	vmulpd  ymm1, ymm1, ymm0
	vaddpd  ymm1, ymm1, (r8, r10, 8)
	vmovupd (r8, r10, 8), ymm1
	addq    $4, r10
	decq    rax
	jmp     .Lupdate_vec_loop
	.Lupdate_scl_start:
	# Scalar update
	cmpq    r10, rsi
	je      .Ladvance_row
	.Lupdate_scl_loop:
	cmpq    r10, rsi
	je      .Ladvance_row
	vmulsd  xmm1, (rdx, r10, 8), xmm3
	vaddsd  (r8, r10, 8), (r8, r10, 8), xmm1
	incl    r10d
	jmp     .Lupdate_scl_loop

	.Ladvance_row:
	# Advance rdx by 8*n
	movq    rsi, rax
	shlq    rax, 3
	addq    rax, rdx
	addq    $8, r9
	decq    rdi
	jnz     .Lrow_loop

	.Ldone:
	vzeroupper
	ret
	.size atax, .-atax
