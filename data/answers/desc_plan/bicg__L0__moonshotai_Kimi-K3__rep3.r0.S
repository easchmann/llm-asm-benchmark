	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Entry:  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#         8(%rsp) = r  (7th arg, loaded before any push)
#
# Register use after prologue:
#   r12 = m            r13 = n            rbx = s base
#   r14 = p base       r15 = r base       rdx = current A row pointer
#   r8  = q base       r9  = m*8 (row bytes / tail bound)
#   rsi = (m & -4)*8 (vector bound)       rdi = i           r10 = j byte offset
#   ymm7/xmm7 = r[i] broadcast (low lane = scalar r[i])
#   ymm0/xmm0 = q accumulator
#   ymm1..ymm5 / xmm1..xmm5 = temporaries

bicg:
	mov	8(%rsp), %rax		# r pointer, before pushes shift the stack
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = m
	mov	%rsi, %r13		# r13 = n
	mov	%rcx, %rbx		# rbx = s
	mov	%r9, %r14		# r14 = p
	mov	%rax, %r15		# r15 = r
	# rdx = A row pointer (advanced per row)
	# r8 = q base

	mov	%r12, %r9
	shl	$3, %r9			# r9 = m*8

	mov	%r12, %rsi
	and	$-4, %rsi
	shl	$3, %rsi		# rsi = (m & -4)*8

	/* Pass 1: s[j] = 0 for j in [0, m) */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10d, %r10d
.Lzero_vec:
	cmp	%rsi, %r10
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rbx,%r10)
	add	$32, %r10
	jmp	.Lzero_vec
.Lzero_tail:
	cmp	%r9, %r10
	jae	.Lzero_done
	vmovsd	%xmm0, (%rbx,%r10)
	add	$8, %r10
	jmp	.Lzero_tail
.Lzero_done:

	/* Pass 2: outer loop over i in [0, n) */
	xor	%edi, %edi		# i = 0
.Louter:
	cmp	%r13, %rdi
	jae	.Ldone

	vbroadcastsd (%r15,%rdi,8), %ymm7	# ymm7 = r[i] in all lanes
	vxorpd	%ymm0, %ymm0, %ymm0		# q accumulator
	xor	%r10d, %r10d			# j byte offset = 0

	/* Inner vector loop: blocks of 4 doubles (32 bytes) */
.Linner_vec:
	cmp	%rsi, %r10
	jae	.Lreduce
	vmovupd	(%rdx,%r10), %ymm1		# A[i][j..j+3]
	vmovupd	(%r14,%r10), %ymm2		# p[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0		# q += A*p (lanes)
	vmovupd	(%rbx,%r10), %ymm4		# s[j..j+3]
	vmulpd	%ymm7, %ymm1, %ymm5		# r[i]*A[i][j..j+3]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx,%r10)		# s += r[i]*A row block
	add	$32, %r10
	jmp	.Linner_vec

	/* Horizontal reduction of ymm0 into scalar in xmm0 */
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# fold lanes 2,3 into 0,1
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0		# scalar total in xmm0 low

	/* Inner scalar tail: remaining m mod 4 elements */
.Linner_tail:
	cmp	%r9, %r10
	jae	.Lrow_done
	vmovsd	(%rdx,%r10), %xmm1		# A[i][j]
	vmovsd	(%r14,%r10), %xmm2		# p[j]
	vmulsd	%xmm2, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0		# q += A[i][j]*p[j]
	vmovsd	(%rbx,%r10), %xmm4		# s[j]
	vmulsd	%xmm7, %xmm1, %xmm5		# r[i]*A[i][j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%r10)		# s[j] += r[i]*A[i][j]
	add	$8, %r10
	jmp	.Linner_tail

.Lrow_done:
	vmovsd	%xmm0, (%r8,%rdi,8)		# q[i] = result
	add	%r9, %rdx			# advance to next A row
	inc	%rdi
	jmp	.Louter

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
