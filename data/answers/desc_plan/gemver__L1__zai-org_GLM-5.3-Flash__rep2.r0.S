# gemver -- x86-64 GNU/AT&T assembly, System V ABI, Linux.
# AVX/AVX2 (256-bit, no AVX-512), no calls, all sizes runtime arguments.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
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
	push %r12
	push %r13
	push %r14
	push %r15
	# After 5 pushes (40 bytes): [rsp+48]=w, [rsp+56]=x, [rsp+64]=y, [rsp+72]=z

	mov %rsi, %rbx                 # rbx = A base
	mov %rdi, %r15                 # r15 = n
	mov %rdi, %rax
	shl $3, %rax                   # rax = stride = 8*n bytes
	mov 48(%rsp), %r14             # r14 = w base
	mov 56(%rsp), %r12             # r12 = x base
	mov 64(%rsp), %r13             # r13 = y base

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rax = stride (kept for the whole function)
#   rsi = running A row pointer (advances by stride per row)
#   rdi = running v1 pointer (advances by stride per row: one full pass per row)
#   r11 = running v2 pointer (advances by stride per row)
#   rdx = running u1 pointer (advances by 8 per row)
#   r8  = running u2 pointer (advances by 8 per row)
#   r10 = outer row countdown; rcx = vector counter; r9 = tail counter
#   ymm5 = broadcast u1[i], ymm6 = broadcast u2[i]
# ------------------------------------------------------------------
	mov %rcx, %rdi                 # v1 run pointer
	mov %r9, %r11                  # v2 run pointer
	mov %r15, %r10
.Lp1row:
	vbroadcastsd (%rdx), %ymm5     # u1[i] broadcast to all lanes
	vbroadcastsd (%r8), %ymm6      # u2[i] broadcast to all lanes
	mov %r15, %rcx
	shr $2, %rcx
	je .Lp1tail
.Lp1vec:
	vmovupd (%rsi), %ymm2          # A row
	vmovupd (%rdi), %ymm3          # v1 row chunk
	vmovupd (%r11), %ymm4          # v2 row chunk
	vmulpd %ymm5, %ymm3, %ymm3     # u1[i]*v1[j]
	vmulpd %ymm6, %ymm4, %ymm4     # u2[i]*v2[j]
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm4, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)
	add $32, %rsi
	add $32, %rdi
	add $32, %r11
	dec %rcx
	jnz .Lp1vec
.Lp1tail:
	mov %r15, %r9
	and $3, %r9
	je .Lp1next
.Lp1tloop:                         # scalar tail; low lane of ymm5/6 = u1[i]/u2[i]
	vmovsd (%rdi), %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vmovsd (%rsi), %xmm2
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd (%r11), %xmm4
	vmulsd %xmm6, %xmm4, %xmm4
	vaddsd %xmm4, %xmm2, %xmm2
	vmovsd %xmm2, (%rsi)
	add $8, %rsi
	add $8, %rdi
	add $8, %r11
	dec %r9
	jnz .Lp1tloop
.Lp1next:
	add %rax, %rsi
	add %rax, %rdi
	add %rax, %r11
	add $8, %rdx
	add $8, %r8
	dec %r10
	jnz .Lp1row

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Reformulated as row-scaled AXPYs over the rows of A (column order is
#   replaced by element-wise accumulation over j of beta*y[j]*A[j][i]).
#   rsi = running A row pointer; rdi = running x pointer (+= stride/row)
#   rdx = running y pointer (+= 8 per row)
#   xmm2 = scalar s = beta*y[j]; ymm3 = broadcast s
#   r10 = outer countdown; rcx = vector counter; r9 = tail counter
# ------------------------------------------------------------------
	mov %r13, %rdx                 # y run pointer
	mov %r12, %rdi                 # x run pointer
	mov %r15, %r10
.Lp2row:
	vmovsd (%rdx), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2     # s = y[j] * beta
	vbroadcastsd %xmm2, %ymm3
	mov %r15, %rcx
	shr $2, %rcx
	je .Lp2tail
.Lp2vec:
	vmovupd (%rsi), %ymm4          # A row
	vmulpd %ymm3, %ymm4, %ymm4     # s * A[j][i]
	vmovupd (%rdi), %ymm5          # x chunk
	vaddpd %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rdi)
	add $32, %rsi
	add $32, %rdi
	dec %rcx
	jnz .Lp2vec
.Lp2tail:
	mov %r15, %r9
	and $3, %r9
	je .Lp2next
.Lp2tloop:
	vmovsd (%rsi), %xmm4
	vmulsd %xmm2, %xmm4, %xmm4
	vmovsd (%rdi), %xmm5
	vaddsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, (%rdi)
	add $8, %rsi
	add $8, %rdi
	dec %r9
	jnz .Lp2tloop
.Lp2next:
	add %rax, %rsi
	add %rax, %rdi
	add $8, %rdx
	dec %r10
	jnz .Lp2row

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]  (single pass over x)
# ------------------------------------------------------------------
	mov 72(%rsp), %rsi             # rsi = z base
	mov %r12, %rdi                 # rdi = x base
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
#   4-lane ymm dot-product accumulator + separate scalar tail
#   accumulator, horizontally reduced at end of each row.
#   rsi = running A row pointer (+= stride/row)
#   rdi = running x pointer (+= stride/row)
#   r11 = running w pointer (+= 8 per row)
#   ymm4 = vector accumulator; xmm5 = scalar tail accumulator
#   r10 = outer countdown; rcx = vector/tail counter; r9 free
# ------------------------------------------------------------------
	mov %r12, %rdi                 # x run pointer
	mov %r14, %r11                 # w run pointer
	mov %r15, %r10
.Lp4row:
	vxorpd %ymm4, %ymm4, %ymm4     # zero 4-lane accumulator
	mov %r15, %rcx
	shr $2, %rcx
	je .Lp4tailz
.Lp4vec:
	vmovupd (%rsi), %ymm6          # A row
	vmulpd (%rdi), %ymm6, %ymm6    # * x chunk
	vaddpd %ymm6, %ymm4, %ymm4
	add $32, %rsi
	add $32, %rdi
	dec %rcx
	jnz .Lp4vec
.Lp4tailz:
	vxorpd %xmm5, %xmm5, %xmm5     # zero scalar tail accumulator
	mov %r15, %rcx
	and $3, %rcx
	je .Lp4red
.Lp4tloop:
	vmovsd (%rsi), %xmm6
	vmulsd (%rdi), %xmm6, %xmm6
	vaddsd %xmm6, %xmm5, %xmm5
	add $8, %rsi
	add $8, %rdi
	dec %rcx
	jnz .Lp4tloop
.Lp4red:
	vextractf128 $1, %ymm4, %xmm6
	vaddpd %xmm6, %xmm4, %xmm4     # lanes: a0+a2, a1+a3
	vhaddpd %xmm4, %xmm4, %xmm4    # lane 0 = full 4-lane sum
	vaddsd %xmm5, %xmm4, %xmm4     # add scalar tail contribution
	vmulsd %xmm0, %xmm4, %xmm4     # dot * alpha
	vmovsd (%r11), %xmm6           # w[i]
	vaddsd %xmm4, %xmm6, %xmm6     # w[i] + alpha*dot
	vmovsd %xmm6, (%r11)
	add $8, %r11
	add %rax, %rsi
	add %rax, %rdi
	dec %r10
	jnz .Lp4row

	vzeroupper
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size gemver, .-gemver
