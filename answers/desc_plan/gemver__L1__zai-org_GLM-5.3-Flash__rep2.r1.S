# gemver -- x86-64 GNU/AT&T assembly, System V ABI, Linux.
# AVX/AVX2 (256-bit, no AVX-512), no calls, all sizes runtime arguments.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Integer args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
# FP args:      xmm0=alpha, xmm1=beta
# Stack args:   [rsp+8]=w (at entry), +16=x, +24=y, +32=z
#
# Phases (order is mandatory):
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * sum_j A[j][i]*y[j]
#   3) x[i]    += z[i]
#   4) w[i]    += alpha * sum_j A[i][j]*x[j]

	.text
	.p2align 4
	.globl gemver
	.type gemver, @function
gemver:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	# 6 pushes (48 bytes): [rsp+56]=w, [rsp+64]=x, [rsp+72]=y, [rsp+80]=z

	mov %rsi, %rbx                 # rbx = A base
	mov %rdi, %r15                 # r15 = n
	mov %rdi, %rax
	shl $3, %rax                   # rax = stride = 8*n bytes (row of A)
	mov 56(%rsp), %r14             # r14 = w base
	mov 64(%rsp), %r12             # r12 = x base
	mov 72(%rsp), %r13             # r13 = y base
	mov %rcx, %rbp                 # rbp = v1 base
	mov %r9, %r11                  # r11 = v2 base

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rsi = running A row pointer (+= stride per row, += 32 per vec iter)
#   rdx = running u1 pointer (+= 8 per row)
#   r8  = running u2 pointer (+= 8 per row)
#   rbp = v1 base, r11 = v2 base (never change)
#   r9  = element index j of the vector chunk (offset in units of 8 bytes)
#   r10 = outer row countdown; rdi = vec counter; rcx = tail counter
#   ymm5 = broadcast u1[i], ymm6 = broadcast u2[i]
# ------------------------------------------------------------------
	mov %r15, %r10
.Lp1row:
	vbroadcastsd (%rdx), %ymm5     # u1[i] broadcast to all lanes
	vbroadcastsd (%r8), %ymm6      # u2[i] broadcast to all lanes
	xor %r9d, %r9d                 # r9 = 8*j offset index
	mov %r15, %rdi
	shr $2, %rdi
	je .Lp1tail
.Lp1vec:
	vmovupd (%rsi), %ymm2          # A row chunk
	vmovupd (%rbp,%r9,8), %ymm3    # v1[j..j+3]
	vmulpd %ymm5, %ymm3, %ymm3
	vmovupd (%r11,%r9,8), %ymm4    # v2[j..j+3]
	vmulpd %ymm6, %ymm4, %ymm4
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm4, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)
	add $32, %rsi
	add $4, %r9
	dec %rdi
	jnz .Lp1vec
.Lp1tail:
	mov %r15, %rcx
	and $3, %rcx
	je .Lp1next
.Lp1tloop:                         # scalar tail; r9 = 4*nv here (or 0)
	vmovsd (%rbp,%r9,8), %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vmovsd (%rsi), %xmm2
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd (%r11,%r9,8), %xmm4
	vmulsd %xmm6, %xmm4, %xmm4
	vaddsd %xmm4, %xmm2, %xmm2
	vmovsd %xmm2, (%rsi)
	add $8, %rsi
	add $8, %r9
	dec %rcx
	jnz .Lp1tloop
.Lp1next:
	add %rax, %rsi                 # next A row (rsi ran exactly n*8 within the row)
	add $8, %rdx
	add $8, %r8
	dec %r10
	jnz .Lp1row

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Reformulated as row-scaled AXPYs: for each row j of (updated) A,
#   s = beta*y[j], and x[i] += s * A[j][i] along the contiguous row.
#   rsi = running A row pointer (starts at A, += stride per row)
#   r12 = x base (base+index addressing, never written)
#   r13 = y base; r11 = running y pointer (+= 8 per row)
#   r10 = outer countdown; rdi = vec counter; rcx = tail counter
#   xmm2 = scalar s; ymm3 = broadcast s
# ------------------------------------------------------------------
	mov %r13, %r11                 # y run pointer
	mov %r15, %r10
	mov %rbx, %rsi                 # A row pointer
.Lp2row:
	vmovsd (%r11), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2     # s = beta * y[j]
	vbroadcastsd %xmm2, %ymm3
	xor %r9d, %r9d
	mov %r15, %rdi
	shr $2, %rdi
	je .Lp2tail
.Lp2vec:
	vmovupd (%rsi), %ymm4          # A[j][i..i+3]
	vmulpd %ymm3, %ymm4, %ymm4
	vmovupd (%r12,%r9,8), %ymm5    # x[i..i+3]
	vaddpd %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%r12,%r9,8)
	add $32, %rsi
	add $4, %r9
	dec %rdi
	jnz .Lp2vec
.Lp2tail:
	mov %r15, %rcx
	and $3, %rcx
	je .Lp2next
.Lp2tloop:
	vmovsd (%rsi), %xmm4
	vmulsd %xmm2, %xmm4, %xmm4
	vmovsd (%r12,%r9,8), %xmm5
	vaddsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, (%r12,%r9,8)
	add $8, %rsi
	add $8, %r9
	dec %rcx
	jnz .Lp2tloop
.Lp2next:
	add %rax, %rsi                 # next A row
	add $8, %r11
	dec %r10
	jnz .Lp2row

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]  (single straight pass over x)
# ------------------------------------------------------------------
	mov 80(%rsp), %rsi             # rsi = z base
	mov %r12, %rdi                 # rdi = x base (running)
	mov %r15, %r10
	shr $2, %r10
	mov %r15, %r9
	and $3, %r9
	test %r10, %r10
	je .Lp3tail
.Lp3vec:
	vmovupd (%rdi), %ymm2
	vaddpd (%rsi), %ymm2, %ymm2
	vmovupd %ymm2, (%rdi)
	add $32, %rdi
	add $32, %rsi
	dec %r10
	jnz .Lp3vec
.Lp3tail:
	test %r9, %r9
	je .Lp3done
.Lp3tloop:
	vmovsd (%rdi), %xmm2
	vaddsd (%rsi), %xmm2, %xmm2
	vmovsd %xmm2, (%rdi)
	add $8, %rdi
	add $8, %rsi
	dec %r9
	jnz .Lp3tloop
.Lp3done:

# ------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
#   4-lane ymm dot accumulator + separate scalar tail accumulator,
#   horizontally reduced at end of each row.
#   rsi = running A row pointer (starts at A, += stride per row)
#   r12 = x base (base+index addressing)
#   r11 = running w pointer (starts at w, += 8 per row)
#   r10 = outer countdown; rdi = vec counter; rcx = tail counter
#   ymm4 = vector accumulator; xmm5 = scalar tail accumulator
# ------------------------------------------------------------------
	mov %r14, %r11                 # w run pointer
	mov %r15, %r10
	mov %rbx, %rsi                 # A row pointer
.Lp4row:
	vxorpd %ymm4, %ymm4, %ymm4     # zero 4-lane accumulator
	xor %r9d, %r9d
	mov %r15, %rdi
	shr $2, %rdi
	je .Lp4tailz
.Lp4vec:
	vmovupd (%rsi), %ymm6          # A[i][j..j+3]
	vmulpd (%r12,%r9,8), %ymm6, %ymm6
	vaddpd %ymm6, %ymm4, %ymm4
	add $32, %rsi
	add $4, %r9
	dec %rdi
	jnz .Lp4vec
.Lp4tailz:
	vxorpd %xmm5, %xmm5, %xmm5     # zero scalar tail accumulator
	mov %r15, %rcx
	and $3, %rcx
	je .Lp4red
.Lp4tloop:
	vmovsd (%rsi), %xmm6
	vmulsd (%r12,%r9,8), %xmm6, %xmm6
	vaddsd %xmm6, %xmm5, %xmm5
	add $8, %rsi
	add $8, %r9
	dec %rcx
	jnz .Lp4tloop
.Lp4red:
	vextractf128 $1, %ymm4, %xmm6
	vaddpd %xmm6, %xmm4, %xmm4     # lanes: a0+a2, a1+a3
	vhaddpd %xmm4, %xmm4, %xmm4    # low lane = full 4-lane sum
	vaddsd %xmm5, %xmm4, %xmm4     # add scalar tail contribution
	vmulsd %xmm0, %xmm4, %xmm4     # * alpha
	vmovsd (%r11), %xmm6           # w[i]
	vaddsd %xmm4, %xmm6, %xmm6     # w[i] + alpha*dot
	vmovsd %xmm6, (%r11)
	add $8, %r11
	add %rax, %rsi                 # next A row
	dec %r10
	jnz .Lp4row

	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size gemver, .-gemver
