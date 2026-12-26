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
#
# Row-pointer invariant (used in phases 1, 2, 4):
#   rsi walks a row of A purely with the in-row element advances
#   (32 bytes per full vector chunk, 8 bytes per tail element).
#   A row holds exactly n doubles = 8*n bytes, so after processing a
#   full row rsi is *already* at the start of the next row.  No extra
#   stride add is done at row end (adding a stride here would skip
#   every other row and run off the end of A).
#
# Index-register convention:
#   %r9 is an ELEMENT offset within the current row and is always
#   used with scale 8 (byte offset = 8 * r9).  Vector chunks add 4
#   (four elements), scalar tail elements add 1 (one element).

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

	mov %rsi, %rbx                 # rbx = A base (kept to restart row walks)
	mov %rdi, %r15                 # r15 = n
	mov 56(%rsp), %r14             # r14 = w base
	mov 64(%rsp), %r12             # r12 = x base
	mov 72(%rsp), %r13             # r13 = y base
	mov %rcx, %rbp                 # rbp = v1 base
	mov %r9, %r11                  # r11 = v2 base
	# rdx = u1 run pointer, r8 = u2 run pointer (used only in phase 1)
	# rsi = A run pointer (used in phases 1, 2, 4)

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rsi = running A row pointer (+= 32 per vec iter, += 8 per tail elem;
#         is at next row start automatically once a full row is done)
#   rdx = u1 run ptr (+= 8 per row), r8 = u2 run ptr (+= 8 per row)
#   rbp = v1 base, r11 = v2 base (fixed)
#   r9  = element offset j within the row (vec: +4, tail: +1)
#   r10 = outer row countdown; rdi = vec chunk count; rcx = tail count
#   ymm5 = broadcast u1[i], ymm6 = broadcast u2[i]
# ------------------------------------------------------------------
	mov %r15, %r10
.Lp1row:
	vbroadcastsd (%rdx), %ymm5     # u1[i] broadcast to all lanes
	vbroadcastsd (%r8), %ymm6      # u2[i] broadcast to all lanes
	xor %r9d, %r9d                 # r9 = element offset j = 0
	mov %r15, %rdi
	shr $2, %rdi                   # nv = n >> 2
	je .Lp1tail
.Lp1vec:
	vmovupd (%rsi), %ymm2          # A[i][j..j+3]
	vmovupd (%rbp,%r9,8), %ymm3    # v1[j..j+3]
	vmulpd %ymm5, %ymm3, %ymm3     # u1[i]*v1[j..]
	vmovupd (%r11,%r9,8), %ymm4    # v2[j..j+3]
	vmulpd %ymm6, %ymm4, %ymm4     # u2[i]*v2[j..]
	vaddpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm4, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)
	add $32, %rsi
	add $4, %r9                    # next chunk: 4 elements
	dec %rdi
	jnz .Lp1vec
.Lp1tail:
	mov %r15, %rcx
	and $3, %rcx                   # r = n & 3
	je .Lp1next
.Lp1tloop:                         # scalar tail; r9 = 4*nv here (or 0)
	vmovsd (%rbp,%r9,8), %xmm3     # v1[j]
	vmulsd %xmm5, %xmm3, %xmm3     # u1[i]*v1[j]
	vmovsd (%r11,%r9,8), %xmm4     # v2[j]
	vmulsd %xmm6, %xmm4, %xmm4     # u2[i]*v2[j]
	vmovsd (%rsi), %xmm2           # A[i][j]
	vaddsd %xmm3, %xmm2, %xmm2
	vaddsd %xmm4, %xmm2, %xmm2
	vmovsd %xmm2, (%rsi)
	add $8, %rsi
	add $1, %r9                    # next element (element index!)
	dec %rcx
	jnz .Lp1tloop
.Lp1next:
	add $8, %rdx                   # next u1 element
	add $8, %r8                    # next u2 element
	dec %r10
	jnz .Lp1row
	# rsi = A + n*(8*n) = one past end of A; re-initialized below.

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Reformulated as row-scaled AXPYs: for each row j of (updated) A,
#   s = beta*y[j], then the whole contiguous row does
#   x[i] += s * A[j][i].  Same terms per element, reordered/rounded
#   slightly differently (accepted).
#   rsi = running A row pointer, r11 = running y pointer (+= 8 per row)
#   r12 = x base (base+index addressing), r10 = outer countdown
#   xmm2 = scalar s, ymm3 = broadcast s, r9 = element offset i
# ------------------------------------------------------------------
	mov %r13, %r11                 # y run pointer
	mov %r15, %r10
	mov %rbx, %rsi                 # A row pointer (A now fully updated)
.Lp2row:
	vmovsd (%r11), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2     # s = beta * y[j]
	vbroadcastsd %xmm2, %ymm3
	xor %r9d, %r9d                 # r9 = element offset i = 0
	mov %r15, %rdi
	shr $2, %rdi
	je .Lp2tail
.Lp2vec:
	vmovupd (%r12,%r9,8), %ymm5    # x[i..i+3]
	vmovupd (%rsi), %ymm4          # A[j][i..i+3]
	vmulpd %ymm3, %ymm4, %ymm4     # s * A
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
	vmovsd (%r12,%r9,8), %xmm5     # x[i]
	vmovsd (%rsi), %xmm4           # A[j][i]
	vmulsd %xmm2, %xmm4, %xmm4     # s * A[j][i]
	vaddsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, (%r12,%r9,8)
	add $8, %rsi
	add $1, %r9                    # next element (element index!)
	dec %rcx
	jnz .Lp2tloop
.Lp2next:
	add $8, %r11                   # next y element (next row j)
	dec %r10
	jnz .Lp2row

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]  (single straight pass over x, pointer-based)
# ------------------------------------------------------------------
	mov 80(%rsp), %rsi             # rsi = z base (run pointer)
	mov %r12, %rdi                 # rdi = x run pointer
	mov %r15, %rax
	shr $2, %rax                   # nv
	mov %r15, %rcx
	and $3, %rcx                   # tail count r
	test %rax, %rax
	je .Lp3tail
.Lp3vec:
	vmovupd (%rdi), %ymm2
	vaddpd (%rsi), %ymm2, %ymm2
	vmovupd %ymm2, (%rdi)
	add $32, %rdi
	add $32, %rsi
	dec %rax
	jnz .Lp3vec
.Lp3tail:
	test %rcx, %rcx
	je .Lp3done
.Lp3tloop:
	vmovsd (%rdi), %xmm2
	vaddsd (%rsi), %xmm2, %xmm2
	vmovsd %xmm2, (%rdi)
	add $8, %rdi
	add $8, %rsi
	dec %rcx
	jnz .Lp3tloop
.Lp3done:

# ------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
#   4-lane ymm dot accumulator + separate scalar tail accumulator,
#   horizontally reduced at the end of each row.
#   rsi = running A row pointer (restarts at A; A/x are up to date)
#   r12 = x base (base+index addressing), r11 = running w pointer
#   r9  = element offset j (vec: +4, tail: +1)
#   ymm4 = vector accumulator, xmm5 = scalar tail accumulator
# ------------------------------------------------------------------
	mov %r14, %r11                 # w run pointer
	mov %r15, %r10
	mov %rbx, %rsi                 # A row pointer
.Lp4row:
	vxorpd %ymm4, %ymm4, %ymm4     # zero 4-lane accumulator
	xor %r9d, %r9d                 # r9 = element offset j = 0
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
	vmovsd (%rsi), %xmm6           # A[i][j]
	vmulsd (%r12,%r9,8), %xmm6, %xmm6  # * x[j]
	vaddsd %xmm6, %xmm5, %xmm5
	add $8, %rsi
	add $1, %r9                    # next element (element index!)
	dec %rcx
	jnz .Lp4tloop
.Lp4red:
	vextractf128 $1, %ymm4, %xmm6  # high lanes: a2, a3
	vaddpd %xmm6, %xmm4, %xmm4     # lanes: a0+a2, a1+a3
	vhaddpd %xmm4, %xmm4, %xmm4    # low lane = full 4-lane sum
	vaddsd %xmm5, %xmm4, %xmm4     # add scalar tail contribution
	vmulsd %xmm0, %xmm4, %xmm4     # * alpha
	vmovsd (%r11), %xmm6           # w[i]
	vaddsd %xmm4, %xmm6, %xmm6     # w[i] + alpha*dot
	vmovsd %xmm6, (%r11)
	add $8, %r11
	dec %r10                       # rsi is already at next row start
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
