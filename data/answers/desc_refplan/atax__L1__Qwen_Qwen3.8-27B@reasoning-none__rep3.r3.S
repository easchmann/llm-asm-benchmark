	.text
	.globl atax
	.type atax, @function
atax:
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# --- Clear y[0..n-1] ---
	# Use rax as a temporary index (caller-saved).
	xorl    r10d, r10d                  # r10 = 0 (element index)
	
	# Vector clear: 4 doubles at a time
	vpxor   ymm0, ymm0, ymm0
.Lclear_vec:
	cmpl    r10d, rsi
	jl      .Lclear_vec_check
.Lclear_vec_check:
	# Check if we can do a full 4-element store
	movl    r10d, eax
	addl    $4, eax
	cmpl    rsi, eax
	jg      .Lclear_scl_start
	vmovupd ymm0, (r8, r10, 8)
	addl    $4, r10d
	cmpl    r10d, rsi
	jle     .Lclear_vec
.Lclear_scl_start:
	# Scalar clear
	cmpl    r10d, rsi
	je      .Lrow_start
.Lclear_scl:
	vxorpd  xmm0, xmm0, xmm0
	vmovsd  xmm0, (r8, r10, 8)
	incl    r10d
	cmpl    r10d, rsi
	jl      .Lclear_scl

.Lrow_start:
	testq   rdi, rdi
	jle     .Ldone

.Lrow_loop:
	# --- Dot product: s = sum_j A[i][j]*x[j] ---
	vpxor   ymm0, ymm0, ymm0
	xorl    r10d, r10d
	
	# Vector part of dot product: 4 at a time
.Ldot_vec:
	cmpl    r10d, rsi
	jl      .Ldot_vec_check
.Ldot_vec_check:
	movl    r10d, eax
	addl    $4, eax
	cmpl    rsi, eax
	jg      .Ldot_scl_start
	vmovupd ymm1, (rdx, r10, 8)
	vmovupd ymm2, (rcx, r10, 8)
	vmulpd  ymm1, ymm1, ymm2
	vaddpd  ymm0, ymm0, ymm1
	addl    $4, r10d
	cmpl    r10d, rsi
	jle     .Ldot_vec
.Ldot_scl_start:
	# Sum the lanes of ymm0 into xmm0
	vextractf128 xmm1, ymm0, 1
	vextractf128 xmm2, ymm0, 0
	vaddpd   xmm1, xmm1, xmm2
	vshufpd  xmm2, xmm1, xmm1, $1
	vaddpd   xmm1, xmm1, xmm2
	vmovsd   xmm3, xmm1

	# Scalar part of dot product
	cmpl    r10d, rsi
	je      .Lstore_tmp
.Ldot_scl:
	vmulsd  xmm1, (rdx, r10, 8), (rcx, r10, 8)
	vaddsd  xmm3, xmm3, xmm1
	incl    r10d
	cmpl    r10d, rsi
	jl      .Ldot_scl

.Lstore_tmp:
	vmovsd  (r9), xmm3

	# --- Update y[j] += A[i][j] * s ---
	# Broadcast s to all 4 lanes of ymm0
	vbroadcastsd ymm0, (r9)
	xorl    r10d, r10d
	
	# Vector update: 4 at a time
.Lupdate_vec:
	cmpl    r10d, rsi
	jl      .Lupdate_vec_check
.Lupdate_vec_check:
	movl    r10d, eax
	addl    $4, eax
	cmpl    rsi, eax
	jg      .Lupdate_scl_start
	vmovupd ymm1, (rdx, r10, 8)
	vmulpd  ymm1, ymm1, ymm0
	vaddpd  ymm1, ymm1, (r8, r10, 8)
	vmovupd (r8, r10, 8), ymm1
	addl    $4, r10d
	cmpl    r10d, rsi
	jle     .Lupdate_vec
.Lupdate_scl_start:
	# Scalar update
	cmpl    r10d, rsi
	je      .Ladvance_row
.Lupdate_scl:
	vmulsd  xmm1, (rdx, r10, 8), xmm3
	vaddsd  (r8, r10, 8), (r8, r10, 8), xmm1
	incl    r10d
	cmpl    r10d, rsi
	jl      .Lupdate_scl

.Ladvance_row:
	# Advance pointers
	# rdx += 8*n, r9 += 8
	movq    rsi, rax
	salq    rax, $3
	addq    rax, rdx
	addq    $8, r9
	decq    rdi
	jnz     .Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size atax, .-atax
