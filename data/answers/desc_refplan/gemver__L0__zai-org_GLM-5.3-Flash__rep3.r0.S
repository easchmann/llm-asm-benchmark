# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# GNU assembler (AT&T syntax), x86-64 System V, AVX (256-bit), no calls.

	.text
	.globl gemver
	.type gemver, @function
gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15			# 6 pushes -> 48 bytes

# Arguments: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, u1=rdx, v1=rcx,
#            u2=r8, v2=r9, w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)

	mov	%rdi, %r14		# r14 = n
	mov	%rsi, %rbp		# rbp = A (base pointer, kept)
	mov	56(%rsp), %rsi		# rsi = w
	mov	64(%rsp), %r10		# r10 = x
	mov	72(%rsp), %rbx		# rbx = y
	mov	80(%rsp), %r12		# r12 = z

	mov	%r14, %r11
	shl	$3, %r11		# r11 = 8*n (row stride of A in bytes)
	mov	%r14, %r15
	and	$-4, %r15		# r15 = n & -4 (vector loop limit)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
	mov	%rbp, %r13		# r13 = current row of A
	xor	%eax, %eax		# rax = i
.Lrow1:
	vbroadcastsd	(%rdx,%rax,8), %ymm2	# ymm2 = u1[i]
	vbroadcastsd	(%r8,%rax,8), %ymm3	# ymm3 = u2[i]
	xor	%edi, %edi		# rdi = j
	jmp	.Lchk1
.Lvec1:
	vmovupd	(%r13,%rdi,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%rdi,8), %ymm5		# v1[j..j+3]
	vmulpd	%ymm5, %ymm2, %ymm5		# u1[i]*v1[j..]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%rdi,8), %ymm5		# v2[j..j+3]
	vmulpd	%ymm5, %ymm3, %ymm5		# u2[i]*v2[j..]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rdi,8)
	add	$4, %rdi
.Lchk1:
	cmp	%r15, %rdi
	jb	.Lvec1
.Ltail1:
	cmp	%r14, %rdi
	jae	.Lrowend1
	vmovsd	(%r13,%rdi,8), %xmm4		# A[i][j]  (scalar tail)
	vmulsd	(%rcx,%rdi,8), %xmm2, %xmm5	# u1[i]*v1[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rdi,8), %xmm3, %xmm5	# u2[i]*v2[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rdi,8)
	inc	%rdi
	jmp	.Ltail1
.Lrowend1:
	add	%r11, %r13		# next row of A
	inc	%rax
	cmp	%r14, %rax
	jb	.Lrow1

# ------------------------------------------------------------------
# Step 2: x[i] += beta * A[j][i] * y[j]   (row-wise: x += (beta*y[j]) * A_row_j)
# ------------------------------------------------------------------
	mov	%rbp, %r13		# r13 = current row of A
	xor	%eax, %eax		# rax = j (row index)
.Lrow2:
	vmovsd	(%rbx,%rax,8), %xmm2		# y[j]
	vmulsd	%xmm2, %xmm1, %xmm2		# beta * y[j]
	vbroadcastsd %xmm2, %ymm2		# broadcast to 4 lanes
	xor	%edi, %edi		# rdi = i (column index)
	jmp	.Lchk2
.Lvec2:
	vmovupd	(%r10,%rdi,8), %ymm3		# x[i..i+3]
	vmovupd	(%r13,%rdi,8), %ymm4		# A[j][i..i+3]
	vmulpd	%ymm4, %ymm2, %ymm4		# beta*y[j] * A[j][i..]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10,%rdi,8)
	add	$4, %rdi
.Lchk2:
	cmp	%r15, %rdi
	jb	.Lvec2
.Ltail2:
	cmp	%r14, %rdi
	jae	.Lrowend2
	vmulsd	(%r13,%rdi,8), %xmm2, %xmm4	# beta*y[j] * A[j][i]
	vaddsd	(%r10,%rdi,8), %xmm4, %xmm4	# + x[i]
	vmovsd	%xmm4, (%r10,%rdi,8)
	inc	%rdi
	jmp	.Ltail2
.Lrowend2:
	add	%r11, %r13
	inc	%rax
	cmp	%r14, %rax
	jb	.Lrow2

# ------------------------------------------------------------------
# Step 3: x[i] += z[i]
# ------------------------------------------------------------------
	xor	%edi, %edi
	jmp	.Lchk3
.Lvec3:
	vmovupd	(%r10,%rdi,8), %ymm3		# x[i..i+3]
	vaddpd	(%r12,%rdi,8), %ymm3, %ymm3	# + z[i..i+3]
	vmovupd	%ymm3, (%r10,%rdi,8)
	add	$4, %rdi
.Lchk3:
	cmp	%r15, %rdi
	jb	.Lvec3
.Ltail3:
	cmp	%r14, %rdi
	jae	.Ldone3
	vmovsd	(%r10,%rdi,8), %xmm3		# x[i]  (scalar tail)
	vaddsd	(%r12,%rdi,8), %xmm3, %xmm3	# + z[i]
	vmovsd	%xmm3, (%r10,%rdi,8)
	inc	%rdi
	jmp	.Ltail3
.Ldone3:

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
	mov	%rbp, %r13		# r13 = current row of A
	vbroadcastsd %xmm0, %ymm2		# ymm2 = alpha
	xor	%eax, %eax		# rax = i
.Lrow4:
	vxorpd	%ymm3, %ymm3, %ymm3		# vector accumulator
	vxorpd	%xmm6, %xmm6, %xmm6		# scalar-tail accumulator
	xor	%edi, %edi		# rdi = j
	jmp	.Lchk4
.Lvec4:
	vmovupd	(%r13,%rdi,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%r10,%rdi,8), %ymm5		# x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	add	$4, %rdi
.Lchk4:
	cmp	%r15, %rdi
	jb	.Lvec4
.Ltail4:
	cmp	%r14, %rdi
	jae	.Lred4
	vmovsd	(%r13,%rdi,8), %xmm4		# A[i][j]  (scalar tail)
	vmulsd	(%r10,%rdi,8), %xmm4, %xmm4	# * x[j]
	vaddsd	%xmm4, %xmm6, %xmm6
	inc	%rdi
	jmp	.Ltail4
.Lred4:
	vextractf128 $1, %ymm3, %xmm4		# high two lanes
	vaddpd	%xmm4, %xmm3, %xmm3		# {v0+v2, v1+v3}
	vhaddpd	%xmm3, %xmm3, %xmm3		# low lane = total dot product
	vaddsd	%xmm6, %xmm3, %xmm3		# + scalar tail
	vmulsd	%xmm3, %xmm0, %xmm3		# alpha * dot
	vaddsd	(%rsi,%rax,8), %xmm3, %xmm3	# + w[i]
	vmovsd	%xmm3, (%rsi,%rax,8)		# w[i] = result
	add	%r11, %r13
	inc	%rax
	cmp	%r14, %rax
	jb	.Lrow4

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size gemver, .-gemver
