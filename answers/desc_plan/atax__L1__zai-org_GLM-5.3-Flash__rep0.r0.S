# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# GNU as, AT&T syntax. Uses AVX (256-bit) + scalar SSE2 doubles. No AVX-512.

	.text
	.globl atax
	.type  atax, @function
atax:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Register map:
	#   rbp = n (preserved)      rbx = row index i
	#   r12 = n*8 (row byte stride)
	#   r13 = current row pointer of A
	#   r14 = x base             r9  = tmp base
	#   r15 = y base             rax = inner counter j
	mov	%rsi, %rbp			# rbp = n
	shl	$3, %rsi
	mov	%rsi, %r12			# r12 = n*8
	mov	%rdx, %r13			# r13 = A
	mov	%rcx, %r14			# r14 = x
	mov	%r8,  %r15			# r15 = y

	# ---------------- Phase 0: zero y[0..n-1] ----------------
	xor	%rax, %rax
	mov	%rbp, %rcx
	and	$~3, %rcx			# rcx = n & ~3 (vector limit)
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmp	%rcx, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%r15,%rax,8)
	add	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	vxorpd	%xmm1, %xmm1, %xmm1
	cmp	%rbp, %rax
	jae	.Lzero_done
	vmovsd	%xmm1, (%r15,%rax,8)
	inc	%rax
	jmp	.Lzero_tail
.Lzero_done:

	# ---------------- Phase 1: outer loop over rows ----------------
	xor	%rbx, %rbx			# i = 0
.Louter:
	cmp	%rdi, %rbx			# i < m ?
	jae	.Ldone

	# --- Phase 1a: tmp[i] = sum_j A[i][j] * x[j] ---
	vxorpd	%ymm0, %ymm0, %ymm0		# vector accumulator
	xor	%rax, %rax			# j = 0
	mov	%rbp, %rsi
	and	$~3, %rsi			# rsi = n & ~3
.Ldot_vec:
	cmp	%rsi, %rax
	jae	.Ldot_hreduce
	vmovupd	(%r13,%rax,8), %ymm2		# A row chunk
	vmovupd	(%r14,%rax,8), %ymm3		# x chunk
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Ldot_vec
.Ldot_hreduce:					# horizontal sum of ymm0
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0		# both lanes = grand total
	# scalar tail of the dot product
	vxorpd	%xmm5, %xmm5, %xmm5
.Ldot_tail:
	cmp	%rbp, %rax
	jae	.Ldot_store
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r14,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	inc	%rax
	jmp	.Ldot_tail
.Ldot_store:
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rbx,8)		# tmp[i] = result

	# --- Phase 1b: y[j] += A[i][j] * tmp[i] ---
	vbroadcastsd	(%r9,%rbx,8), %ymm1	# broadcast tmp[i]
	xor	%rax, %rax			# j = 0
	mov	%rbp, %rsi
	and	$~3, %rsi			# rsi = n & ~3
.Laxpy_vec:
	cmp	%rsi, %rax
	jae	.Laxpy_tail
	vmovupd	(%r13,%rax,8), %ymm2		# A row chunk
	vmulpd	%ymm1, %ymm2, %ymm2		# *= tmp[i]
	vmovupd	(%r15,%rax,8), %ymm3		# y chunk
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%rax,8)
	add	$4, %rax
	jmp	.Laxpy_vec
.Laxpy_tail:
	cmp	%rbp, %rax
	jae	.Laxpy_end
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r9,%rbx,8), %xmm4, %xmm4	# *= tmp[i]
	vaddsd	(%r15,%rax,8), %xmm4, %xmm3
	vmovsd	%xmm3, (%r15,%rax,8)
	inc	%rax
	jmp	.Laxpy_tail
.Laxpy_end:
	inc	%rbx				# i++
	add	%r12, %r13			# advance to next row of A
	jmp	.Louter

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	atax, .-atax
