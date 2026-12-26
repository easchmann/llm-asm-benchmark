	.text
	.globl gesummv
	.type gesummv, @function
gesummv:
	# rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta

	# Save base pointers
	movq    r10, rdi      # r10 = n
	movq    r11, rsi      # r11 = A base
	movq    r12, rdx      # r12 = B base
	movq    r13, rcx      # r13 = tmp
	movq    r14, r8       # r14 = x base
	movq    r15, r9       # r15 = y

	# Compute row stride (8*n)
	movq    rax, rdi
	shlq    rax, $3       # rax = 8*n

	# n & -4
	movq    rcx, rdi
	andq    rcx, -4       # rcx = n & -4

	# Row loop
	xorq    rdi, rdi      # rdi = i = 0
	movq    rsi, r11      # rsi = A row pointer
	movq    rdx, r12      # rdx = B row pointer

.row_loop:
	cmpq    rdi, r10
	je      .done

	# Clear accumulators
	vxorps  ymm2, ymm2, ymm2
	vxorps  ymm3, ymm3, ymm3

	# Vector part
	movq    rax, rcx      # rax = n & -4
	shrq    rax, $2       # rax = (n&-4)/4 = number of 4-groups

	testq   rax, rax
	jz      .scalar_part

	movq    r8, r14       # r8 = x pointer (starts at x[0])
	movq    r9, rax       # r9 = iteration counter

.vec_loop:
	vmovupd ymm4, (rsi)
	vmovupd ymm5, (rdx)
	vmovupd ymm0, (r8)

	vmulpd  ymm4, ymm4, ymm0
	vaddpd  ymm2, ymm2, ymm4

	vmulpd  ymm5, ymm5, ymm0
	vaddpd  ymm3, ymm3, ymm5

	addq    rsi, $32
	addq    rdx, $32
	addq    r8, $32

	decq    r9
	jnz     .vec_loop

	# Reduce ymm2 to scalar in xmm2
	vextractf128 xmm4, ymm2, $1
	vaddpd   xmm4, xmm4, ymm2
	vpermpd  xmm5, xmm4, $1
	vaddpd   xmm4, xmm4, xmm5
	vmovsd   xmm2, xmm4

	# Reduce ymm3 to scalar in xmm3
	vextractf128 xmm4, ymm3, $1
	vaddpd   xmm4, xmm4, ymm3
	vpermpd  xmm5, xmm4, $1
	vaddpd   xmm4, xmm4, xmm5
	vmovsd   xmm3, xmm4

.scalar_part:
	# rax was overwritten. Recompute n%4
	movq    rax, r10
	andq    rax, $3

	testq   rax, rax
	jz      .after_scalar

.scalar_loop:
	vmovsd  xmm4, (rsi)
	vmovsd  xmm5, (r8)
	vmulsd  xmm4, xmm4, xmm5
	vaddsd  xmm2, xmm2, xmm4

	vmovsd  xmm4, (rdx)
	vmulsd  xmm4, xmm4, xmm5
	vaddsd  xmm3, xmm3, xmm4

	addq    rsi, $8
	addq    rdx, $8
	addq    r8, $8

	decq    rax
	jnz     .scalar_loop

.after_scalar:
	# rdi = i, compute byte offset i*8
	movq    rax, rdi
	shlq    rax, $3

	# tmp[i] = xmm2
	vmovsd  (r13, rax, 1), xmm2

	# y[i] = alpha*xmm2 + beta*xmm3
	vmulsd  xmm4, xmm2, xmm0
	vmulsd  xmm5, xmm3, xmm1
	vaddsd  xmm4, xmm4, xmm5
	vmovsd  (r15, rax, 1), xmm4

	# Advance to next row: add 8*n to rsi and rdx
	movq    rax, r10
	shlq    rax, $3
	addq    rsi, rax
	addq    rdx, rax

	incq    rdi
	jmp     .row_loop

.done:
	vzeroupper
	ret
	.size gesummv, .-gesummv
