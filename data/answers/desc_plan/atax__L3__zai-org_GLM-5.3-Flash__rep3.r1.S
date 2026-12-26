# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	.text
	.globl atax
	.type atax, @function
atax:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# ------------------------------------------------------------------
	# Register setup
	#   r10 = n (element count, persistent)
	#   r11 = n * 8 (row byte stride, scalar-tail bound)
	#   rdx = A base (persists for reset of phase 2)
	#   rbx = current A row base
	#   r12 = x, r13 = y, r14 = tmp, r15 = row index i
	#   rdi = m (loop limit, untouched)
	#   vector tail bound (n & ~3)*8 kept in a spare register below
	# ------------------------------------------------------------------
	mov	%rsi, %r10		# r10 = n
	mov	%rdx, %rbx		# rbx = A base
	# r11 = n * 8
	mov	%r10, %r11
	shl	$3, %r11
	# xmm-based limit register: use rsi now that n is saved
	# (n & ~3) * 8 -> keep in a dedicated register rsi
	mov	%r10, %rsi
	and	$-4, %rsi
	shl	$3, %rsi		# rsi = (n & ~3) * 8 (vector-loop limit)
	mov	%rcx, %r12		# r12 = x
	mov	%r8, %r13		# r13 = y
	mov	%r9, %r14		# r14 = tmp
	# rdi = m unchanged; rdx = A unchanged; r10 = n available if needed

	# ------------------------------------------------------------------
	# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
	# ------------------------------------------------------------------
	xor	%r15, %r15		# row index i = 0

.P1:
	vxorpd	%ymm3, %ymm3, %ymm3	# vector accumulator = 0
	xor	%rax, %rax		# byte offset

.P1v:
	cmp	%rsi, %rax
	jae	.P1h
	vmovupd	(%r12,%rax), %ymm0	# x[j..j+3]
	vmulpd	(%rbx,%rax), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	add	$32, %rax
	jmp	.P1v

	# Horizontal reduction of the 4-wide accumulator to a scalar
.P1h:
	vextractf128	$1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm3	# low pair = s0+s2, s1+s3
	vhaddpd	%xmm3, %xmm3, %xmm3	# both lanes = full sum

	# Scalar tail: elements (n & ~3) .. n-1
.P1t:
	cmp	%r11, %rax
	jae	.P1s
	vmovsd	(%r12,%rax), %xmm0
	mulsd	(%rbx,%rax), %xmm0
	addsd	%xmm0, %xmm3
	add	$8, %rax
	jmp	.P1t

.P1s:
	vmovsd	%xmm3, (%r14,%r15,8)	# tmp[i] = result
	inc	%r15
	add	%r11, %rbx		# advance to next A row
	cmp	%rdi, %r15
	jb	.P1

	# ------------------------------------------------------------------
	# Phase 2, step A: zero y[0..n-1]
	# ------------------------------------------------------------------
	vxorpd	%ymm3, %ymm3, %ymm3	# ymm3 = 0 (implies xmm3 = 0)
	xor	%rax, %rax

.P2z:
	cmp	%rsi, %rax
	jae	.P2zt
	vmovupd	%ymm3, (%r13,%rax)
	add	$32, %rax
	jmp	.P2z

.P2zt:
	cmp	%r11, %rax
	jae	.P2zd
	vmovsd	%xmm3, (%r13,%rax)
	add	$8, %rax
	jmp	.P2zt

.P2zd:

	# ------------------------------------------------------------------
	# Phase 2, step B: y[j] += tmp[i] * A[i*n+j]  (axpy per row)
	# ------------------------------------------------------------------
	mov	%rdx, %rbx		# reset row base to A
	xor	%r15, %r15

.P2:
	# scalar and broadcast copies of tmp[i]
	vmovsd	(%r14,%r15,8), %xmm0
	vmovddup	(%r14,%r15,8), %ymm0	# ymm0 = tmp[i] in all lanes
	xor	%rax, %rax

.P2v:
	cmp	%rsi, %rax
	jae	.P2t
	vmovupd	(%r13,%rax), %ymm1	# y element vector
	vmulpd	(%rbx,%rax), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax)
	add	$32, %rax
	jmp	.P2v

	# Scalar tail
.P2t:
	cmp	%r11, %rax
	jae	.P2d
	vmovsd	(%rbx,%rax), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r13,%rax), %xmm1
	vmovsd	%xmm1, (%r13,%rax)
	add	$8, %rax
	jmp	.P2t

.P2d:
	inc	%r15
	add	%r11, %rbx
	cmp	%rdi, %r15
	jb	.P2

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size atax, .-atax
