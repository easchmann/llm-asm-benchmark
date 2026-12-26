# atax: y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# GNU assembler, AT&T syntax, System V x86-64, AVX (no AVX-512, no FMA)

	.text
	.globl atax
	.type atax, @function
atax:
	# Args: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %rbx		# rbx = n
	mov	%r9,  %rbp		# rbp = tmp
	mov	%rdi, %r12		# r12 = m
	mov	%rdx, %r13		# r13 = A
	mov	%rcx, %r14		# r14 = x
	mov	%r8,  %r15		# r15 = y

	mov	%rbx, %r10
	shl	$3, %r10		# r10 = rowbytes = n * 8 (persists across phases)

# ---------------- Phase 0: zero y (n doubles) ----------------
	mov	%r15, %rdi		# rdi walks y
	mov	%rbx, %rcx
	shr	$2, %rcx		# vector iterations = n >> 2
	vxorpd	%ymm1, %ymm1, %ymm1
	test	%rcx, %rcx
	jz	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm1, (%rdi)		# store 4 zeros
	add	$32, %rdi
	dec	%rcx
	jnz	.Lzero_vec
.Lzero_tail:
	mov	%rbx, %rcx
	and	$3, %rcx		# tail = n & 3
	vxorpd	%xmm0, %xmm0, %xmm0
	test	%rcx, %rcx
	jz	.Lzero_done
.Lzero_tail_loop:
	vmovsd	%xmm0, (%rdi)
	add	$8, %rdi
	dec	%rcx
	jnz	.Lzero_tail_loop
.Lzero_done:

# ---------------- Phase 1: tmp[i] = dot(A[i,:], x) ----------------
# NOTE: r11 walks the entire row inside the loops (8*n bytes), so it ends
# each row iteration already pointing at the start of the next row.
	mov	%r12, %rdi		# row counter
	mov	%r13, %r11		# current row pointer of A
	mov	%rbp, %rdx		# tmp write pointer
.Lrow1:
	mov	%r14, %rsi		# rsi = x base (reset each row)
	mov	%rbx, %rcx
	shr	$2, %rcx		# vector iterations = n >> 2
	mov	%rbx, %r8
	and	$3, %r8			# tail count = n & 3
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator

	test	%rcx, %rcx
	jz	.Ldot_tail
.Ldot_vec:
	vmovupd	(%r11), %ymm1		# ymm1 = A row segment
	vmovupd	(%rsi), %ymm2		# ymm2 = x segment
	vmulpd	%ymm1, %ymm2, %ymm2	# ymm2 = ymm2 * ymm1
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 = ymm0 + ymm2
	add	$32, %r11
	add	$32, %rsi
	dec	%rcx
	jnz	.Ldot_vec
.Ldot_tail:
	test	%r8, %r8
	jz	.Ldot_hsum
.Ldot_tail_loop:
	vmovsd	(%r11), %xmm1		# xmm1 = A[i][j]
	vmulsd	(%rsi), %xmm1, %xmm1	# xmm1 = xmm1 * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 += xmm1
	add	$8, %r11
	add	$8, %rsi
	dec	%r8
	jnz	.Ldot_tail_loop
.Ldot_hsum:
	# horizontal sum of ymm0 ([a,b,c,d]) into xmm0 lane 0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [c,d]
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a+c, b+d]
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 lane0 = b+d
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 = (a+c) + (b+d)
	vmovsd	%xmm0, (%rdx)		# tmp[i] = result

	add	$8, %rdx		# next tmp element
	dec	%rdi
	jnz	.Lrow1

# ---------------- Phase 2: y[j] += tmp[i] * A[i*n+j] ----------------
	mov	%r12, %rdi		# row counter
	mov	%r13, %r11		# A row pointer
	mov	%rbp, %rdx		# tmp read pointer
.Lrow2:
	vbroadcastsd (%rdx), %ymm1	# ymm1 = tmp[i] in all lanes (lane0 for tail)
	mov	%r15, %rsi		# rsi = y base (reset each row)
	mov	%rbx, %rcx
	shr	$2, %rcx		# vector iterations = n >> 2
	mov	%rbx, %r8
	and	$3, %r8			# tail count = n & 3

	test	%rcx, %rcx
	jz	.Lupd_tail
.Lupd_vec:
	vmovupd	(%rsi), %ymm0		# load y
	vmovupd	(%r11), %ymm2		# load A row segment
	vmulpd	%ymm1, %ymm2, %ymm2	# ymm2 = ymm2 * tmp[i]
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 = ymm0 + ymm2
	vmovupd	%ymm0, (%rsi)		# store y
	add	$32, %r11
	add	$32, %rsi
	dec	%rcx
	jnz	.Lupd_vec
.Lupd_tail:
	test	%r8, %r8
	jz	.Lnext_row2
.Lupd_tail_loop:
	vmovsd	(%rsi), %xmm0		# y[j]
	vmovsd	(%r11), %xmm2		# A[i][j]
	vmulsd	%xmm1, %xmm2, %xmm2	# xmm2 = xmm2 * tmp[i]
	vaddsd	%xmm2, %xmm0, %xmm0	# xmm0 += xmm2
	vmovsd	%xmm0, (%rsi)
	add	$8, %r11
	add	$8, %rsi
	dec	%r8
	jnz	.Lupd_tail_loop
.Lnext_row2:
	add	$8, %rdx		# next tmp element
	dec	%rdi
	jnz	.Lrow2

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size atax, .-atax
