	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, where A is unit lower triangular
# (diagonal implicitly 1, only entries A[k*m+i] with k > i are used).
#
#   C(i,j) = B(i,j) + sum_{k=i+1}^{m-1} A[k*m+i] * B[k*n+j]
#   B(i,j) = alpha * C(i,j)
#
# Rows are produced for i = 0 .. m-1.  Output row i only reads rows k > i,
# which have not been overwritten yet, so the in-place sweep is safe.
#
# Arguments (System V):
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Register use after setup:
#   rdi = m                  rsi = n (low two bits select tail paths)
#   rcx = &B[i*n] (row i)    r8  = i
#   r9  = k                  r10 = &B[k*n] (row k)
#   r11 = byte offset in current row
#   rax = &A[(i+1)*m + i]    r12 = &A[k*m + i]
#   r13 = 8*m (A row stride) r14 = 8*n (B row stride)
#   r15 = 8*(n & -4) (end offset of full 4-double groups)
#   ymm1/xmm1 = alpha broadcast to all lanes
#   ymm2/xmm2 = coefficient, ymm3/xmm3 = accumulator, ymm4/xmm4 = temp

trmm:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(,%rdi,8), %r13		# r13 = 8*m
	leaq	(,%rsi,8), %r14		# r14 = 8*n
	movq	%rsi, %r15
	andq	$-4, %r15		# n rounded down to a multiple of 4
	leaq	(,%r15,8), %r15		# r15 = 8*(n & -4)

	vbroadcastsd %xmm0, %ymm1	# ymm1 = (alpha, alpha, alpha, alpha)

	xorl	%r8d, %r8d		# i = 0
	leaq	(%rdx,%r13), %rax	# rax = &A[1*m + 0] = &A[(i+1)*m + i]

.Louter:
	cmpq	%rdi, %r8		# while (i < m)
	jge	.Ldone

	xorl	%r11d, %r11d		# byte offset j = 0

# ---- full 4-double groups ----------------------------------------------
.Lvec:
	cmpq	%r15, %r11		# while (offset < full-vector limit)
	jge	.Lpair_check

	vmovupd	(%rcx,%r11), %ymm3	# acc = B[i][j..j+3] (unit diagonal)
	leaq	1(%r8), %r9		# k = i + 1
	leaq	(%rcx,%r14), %r10	# r10 = &B[(i+1)*n]
	movq	%rax, %r12		# r12 = &A[(i+1)*m + i]
.Lkvec:
	cmpq	%rdi, %r9		# while (k < m)
	jge	.Lkvec_done
	vbroadcastsd (%r12), %ymm2	# A[k*m + i]
	vmovupd	(%r10,%r11), %ymm4	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3	# acc += A[k*m+i] * B[k][j..j+3]
	incq	%r9
	addq	%r14, %r10		# next B row
	addq	%r13, %r12		# next A row
	jmp	.Lkvec
.Lkvec_done:
	vmulpd	%ymm1, %ymm3, %ymm3	# acc *= alpha
	vmovupd	%ymm3, (%rcx,%r11)	# store B[i][j..j+3]
	addq	$32, %r11
	jmp	.Lvec

# ---- optional 2-double tail ---------------------------------------------
.Lpair_check:
	testq	$2, %rsi		# bit 1 of n => a 2-double tail
	jz	.Lscalar_check

	vmovupd	(%rcx,%r11), %xmm3	# acc = B[i][j..j+1]
	leaq	1(%r8), %r9
	leaq	(%rcx,%r14), %r10
	movq	%rax, %r12
.Lkpair:
	cmpq	%rdi, %r9
	jge	.Lkpair_done
	vmovddup (%r12), %xmm2		# A[k*m + i] in both lanes
	vmovupd	(%r10,%r11), %xmm4
	vmulpd	%xmm2, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	incq	%r9
	addq	%r14, %r10
	addq	%r13, %r12
	jmp	.Lkpair
.Lkpair_done:
	vmulpd	%xmm1, %xmm3, %xmm3	# acc *= alpha (lanes 0-1)
	vmovupd	%xmm3, (%rcx,%r11)
	addq	$16, %r11

# ---- optional 1-double tail ---------------------------------------------
.Lscalar_check:
	testq	$1, %rsi		# bit 0 of n => a 1-double tail
	jz	.Lrow_done

	vmovsd	(%rcx,%r11), %xmm3	# acc = B[i][j]
	leaq	1(%r8), %r9
	leaq	(%rcx,%r14), %r10
	movq	%rax, %r12
.Lkscalar:
	cmpq	%rdi, %r9
	jge	.Lkscalar_done
	vmovsd	(%r12), %xmm2		# A[k*m + i]
	vmovsd	(%r10,%r11), %xmm4	# B[k][j]
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%r9
	addq	%r14, %r10
	addq	%r13, %r12
	jmp	.Lkscalar
.Lkscalar_done:
	vmulsd	%xmm1, %xmm3, %xmm3	# acc *= alpha (low lane)
	vmovsd	%xmm3, (%rcx,%r11)

# ---- advance to next output row -----------------------------------------
.Lrow_done:
	addq	%r13, %rax		# rax += 8*(m+1):
	addq	$8, %rax		#   &A[(i+1)*m+i] -> &A[(i+2)*m+(i+1)]
	addq	%r14, %rcx		# next B row
	incq	%r8			# i++
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
