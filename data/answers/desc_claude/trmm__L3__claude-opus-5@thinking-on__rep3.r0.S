	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Register map after setup:
#   r8  = outer counter (= m-1-i, also # of k iterations for row i)
#   r9  = pointer to row i of B
#   r10 = row stride of B in bytes (n*8)
#   r11 = row stride of A in bytes (m*8)
#   r14 = (n & ~3)*8  : byte limit of the 4-wide vector part
#   rbx = &A[(i+1)*m + i]
#   rdx = running copy of rbx over k
#   r12 = remaining k iterations
#   r13,r15,rbp,rcx = pointers to rows k, k+1, k+2, k+3 of B
#   rax = byte offset within a row
#   ymm15 = alpha broadcast

trmm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	vbroadcastsd %xmm0, %ymm15		# alpha in all lanes

	mov	%rsi, %r10
	shl	$3, %r10			# n*8
	mov	%rdi, %r11
	shl	$3, %r11			# m*8
	mov	%rsi, %r14
	and	$-4, %r14
	shl	$3, %r14			# (n & ~3)*8

	mov	%rcx, %r9			# row 0 of B
	lea	(%rdx,%r11), %rbx		# &A[1*m + 0]
	mov	%rdi, %r8
	dec	%r8				# m-1

.Louter:
	mov	%r8, %r12			# k iterations for this row
	lea	(%r9,%r10), %r13		# row k = i+1
	mov	%rbx, %rdx			# &A[(i+1)*m + i]

# ---------------- k unrolled by 4 ----------------
.Lk4:
	cmp	$4, %r12
	jl	.Lk1check

	vbroadcastsd (%rdx), %ymm8
	vbroadcastsd (%rdx,%r11), %ymm9
	lea	(%rdx,%r11,2), %rsi
	vbroadcastsd (%rsi), %ymm10
	vbroadcastsd (%rsi,%r11), %ymm11

	lea	(%r13,%r10), %r15
	lea	(%r13,%r10,2), %rbp
	lea	(%rbp,%r10), %rcx

	xor	%rax, %rax
	cmp	%r14, %rax
	jae	.Lk4tail
.Lk4v:
	vmovupd	(%r9,%rax), %ymm0
	vmovupd	(%r13,%rax), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r15,%rax), %ymm2
	vmulpd	%ymm9, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rbp,%rax), %ymm3
	vmulpd	%ymm10, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	(%rcx,%rax), %ymm4
	vmulpd	%ymm11, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9,%rax)
	add	$32, %rax
	cmp	%r14, %rax
	jb	.Lk4v
.Lk4tail:
	cmp	%r10, %rax
	jae	.Lk4done
.Lk4s:
	vmovsd	(%r9,%rax), %xmm0
	vmovsd	(%r13,%rax), %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r15,%rax), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rbp,%rax), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rcx,%rax), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lk4s
.Lk4done:
	lea	(%rcx,%r10), %r13		# row k += 4 rows
	lea	(%rdx,%r11,4), %rdx		# A ptr += 4 rows
	sub	$4, %r12
	jmp	.Lk4

# ---------------- leftover k, one at a time ----------------
.Lk1check:
	test	%r12, %r12
	jz	.Lscale
.Lk1:
	vbroadcastsd (%rdx), %ymm8
	xor	%rax, %rax
	cmp	%r14, %rax
	jae	.Lk1tail
.Lk1v:
	vmovupd	(%r13,%rax), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	(%r9,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rax)
	add	$32, %rax
	cmp	%r14, %rax
	jb	.Lk1v
.Lk1tail:
	cmp	%r10, %rax
	jae	.Lk1done
.Lk1s:
	vmovsd	(%r13,%rax), %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	(%r9,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lk1s
.Lk1done:
	add	%r10, %r13
	add	%r11, %rdx
	dec	%r12
	jnz	.Lk1

# ---------------- scale row i by alpha ----------------
.Lscale:
	xor	%rax, %rax
	cmp	%r14, %rax
	jae	.Lsctail
.Lscv:
	vmulpd	(%r9,%rax), %ymm15, %ymm0
	vmovupd	%ymm0, (%r9,%rax)
	add	$32, %rax
	cmp	%r14, %rax
	jb	.Lscv
.Lsctail:
	cmp	%r10, %rax
	jae	.Lscdone
.Lscs:
	vmulsd	(%r9,%rax), %xmm15, %xmm0
	vmovsd	%xmm0, (%r9,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lscs
.Lscdone:
	add	%r10, %r9			# next row of B
	lea	8(%rbx,%r11), %rbx		# &A[(i+2)*m + (i+1)]
	dec	%r8
	jns	.Louter

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
