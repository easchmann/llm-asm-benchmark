# ---------------------------------------------------------------------------
# gemver — x86-64, GNU assembler (AT&T syntax), System V AMD64 ABI, Linux.
#
# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Argument registers (SysV):
#   n -> rdi, alpha -> xmm0, beta -> xmm1, A -> rsi, u1 -> rdx, v1 -> rcx,
#   u2 -> r8, v2 -> r9, w -> 8(rsp), x -> 16(rsp), y -> 24(rsp), z -> 32(rsp)
#   (stack offsets relative to rsp at function entry, i.e. after the call
#    pushed the return address at 0(rsp)).
#
# Computation (term-by-term, identical FP rounding to the plain C loops):
#   for i, j:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   for i, j:  x[i]    += beta * A[j][i] * y[j]
#   for i:     x[i]    += z[i]
#   for i, j:  w[i]    += alpha * A[i][j] * x[j]
#
# The second loop is flipped (outer over j) so A is traversed row-major;
# this is safe: every x[i] still receives its terms for j = 0..n-1 in
# ascending order, so the rounding sequence per element is unchanged.
# Only SSE2 is used (movupd/mulpd/addpd 2-lane vectors; lanes never mix
# data, so per-element results are bit-identical to scalar code).
# ---------------------------------------------------------------------------

	.text
	.globl gemver
	.type gemver, @function
	.p2align 4
gemver:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub  $24, %rsp              # locals: alpha at 0(%rsp), beta at 8(%rsp)

	movsd %xmm0, (%rsp)         # spill alpha
	movsd %xmm1, 8(%rsp)        # spill beta

	mov  %rdi, %rbx             # rbx = n
	mov  %rdx, %r12             # r12 = u1
	mov  %rcx, %r13             # r13 = v1
	mov  %r8,  %r14             # r14 = u2
	mov  %r9,  %r15             # r15 = v2
	mov  %rsi, %rax             # rax = base of current row of A
	mov  %rbx, %rbp
	shr  $1, %rbp               # rbp = n/2 : number of 2-element pairs per row

# =====================  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]  ===============
	xor  %r10, %r10             # i = 0
.L1_row:
	movsd (%r12,%r10,8), %xmm0  # u1[i]
	unpcklpd %xmm0, %xmm0       # broadcast to both lanes
	movsd (%r14,%r10,8), %xmm1  # u2[i]
	unpcklpd %xmm1, %xmm1       # broadcast to both lanes
	xor  %r11, %r11             # byte offset of column j ( = 8*j )
	mov  %rbp, %rcx             # pair count
	test %rcx, %rcx
	je   .L1_tail
.L1_pair:
	movupd (%r13,%r11), %xmm2   # v1[j] , v1[j+1]
	mulpd  %xmm0, %xmm2         # * u1[i]
	movupd (%rax,%r11), %xmm3   # A[i][j] , A[i][j+1]
	addpd  %xmm2, %xmm3         # A + u1[i]*v1[j]
	movupd (%r15,%r11), %xmm2   # v2[j] , v2[j+1]
	mulpd  %xmm1, %xmm2         # * u2[i]
	addpd  %xmm2, %xmm3         # ... + u2[i]*v2[j]
	movupd %xmm3, (%rax,%r11)
	add  $16, %r11
	dec  %rcx
	jne  .L1_pair
.L1_tail:
	testb $1, %bl               # odd n -> one trailing element
	je   .L1_next
	movsd (%r13,%r11), %xmm2    # v1[n-1]
	mulsd %xmm0, %xmm2          # * u1[i]
	movsd (%rax,%r11), %xmm3    # A[i][n-1]
	addsd %xmm2, %xmm3
	movsd (%r15,%r11), %xmm2    # v2[n-1]
	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm3
	movsd %xmm3, (%rax,%r11)
.L1_next:
	lea   (%rax,%rbx,8), %rax   # advance to next row
	inc   %r10
	cmp   %rbx, %r10
	jb    .L1_row

# =====================  x[i] += beta * A[j][i] * y[j]  ======================
	mov  88(%rsp), %r12         # r12 = x
	mov  96(%rsp), %r13         # r13 = y
	mov  %rsi, %r15             # r15 = base of current row of A
	movsd 8(%rsp), %xmm5
	unpcklpd %xmm5, %xmm5       # beta in both lanes
	xor  %r10, %r10             # j = 0 (row index of A / index of y)
.L2_row:
	movsd (%r13,%r10,8), %xmm4  # y[j]
	unpcklpd %xmm4, %xmm4       # broadcast
	mov  %r12, %r14             # running pointer into x
	mov  %r15, %rax             # running pointer into row j of A
	xor  %r11, %r11             # byte offset of column i ( = 8*i )
	mov  %rbp, %rcx             # pair count
	test %rcx, %rcx
	je   .L2_tail
.L2_pair:
	movupd (%rax,%r11), %xmm3   # A[j][i] , A[j][i+1]
	mulpd  %xmm5, %xmm3         # * beta
	mulpd  %xmm4, %xmm3         # * y[j]
	movupd (%r14), %xmm6        # x[i] , x[i+1]
	addpd  %xmm3, %xmm6
	movupd %xmm6, (%r14)
	add  $16, %r11
	add  $16, %r14
	dec  %rcx
	jne  .L2_pair
.L2_tail:
	testb $1, %bl               # odd n -> one trailing element
	je   .L2_next
	movsd (%rax,%r11), %xmm0    # A[j][n-1]
	mulsd %xmm5, %xmm0          # * beta
	mulsd (%r13,%r10,8), %xmm0  # * y[j]
	movsd (%r14), %xmm6         # x[n-1]
	addsd %xmm0, %xmm6
	movsd %xmm6, (%r14)
.L2_next:
	lea   (%r15,%rbx,8), %r15   # advance to next row
	inc   %r10
	cmp   %rbx, %r10
	jb    .L2_row

# =====================  x[i] += z[i]  =======================================
	mov  104(%rsp), %r14        # r14 = z
	xor  %r10, %r10             # i = 0
.L3:
	movsd (%r12,%r10,8), %xmm0
	addsd (%r14,%r10,8), %xmm0
	movsd %xmm0, (%r12,%r10,8)
	inc   %r10
	cmp   %rbx, %r10
	jb    .L3

# =====================  w[i] += alpha * A[i][j] * x[j]  =====================
	mov  80(%rsp), %r13         # r13 = w
	mov  %rsi, %r15             # r15 = base of current row (starts at A[0][0])
	movsd (%rsp), %xmm1         # alpha
	xor  %r10, %r10             # i = 0
.L4_row:
	movsd (%r13,%r10,8), %xmm2  # w[i] accumulator
	xor  %r11, %r11             # j = 0
.L4_col:
	movsd (%r15), %xmm0         # A[i][j]
	mulsd %xmm1, %xmm0          # * alpha
	mulsd (%r12,%r11,8), %xmm0  # * x[j]
	addsd %xmm0, %xmm2
	add  $8, %r15
	inc   %r11
	cmp   %rbx, %r11
	jb    .L4_col
	movsd %xmm2, (%r13,%r10,8)
	inc   %r10
	cmp   %rbx, %r10
	jb    .L4_row

	add  $24, %rsp
	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbx
	pop  %rbp
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
