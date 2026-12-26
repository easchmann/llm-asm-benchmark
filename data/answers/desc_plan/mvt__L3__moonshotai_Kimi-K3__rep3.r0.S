	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Computes x1 += A * y_1 and x2 += A^T * y_2 in a single pass over A:
# for each row i, the row chunk in registers is used both for the row
# dot product (x1[i]) and, scaled by y_2[i], to update x2[j..j+3].
#
# Register use during the loops (no callee-saved registers, no stack frame):
#   rdi = n*8          (row stride in bytes, outer/inner bound)
#   r10 = (n*8) & -32  (vectorized inner-loop bound: 32*floor(n/4))
#   r9  = current row pointer of A (advances by rdi per row)
#   r11 = i*8          (row byte offset)
#   rax = j*8          (column byte offset, reset each row)
#   ymm0 = row dot-product accumulator
#   ymm1 = A row chunk / x2 update value
#   ymm2 = A*y_1 products
#   ymm3 = y_2[i] broadcast to all four lanes

mvt:
	shl	$3, %rdi		# rdi = n * 8 (row length/stride in bytes)
	mov	%rdi, %r10
	and	$-32, %r10		# r10 = 32 * floor(n/4): vector loop bound
	xor	%r11d, %r11d		# r11 = i*8 = 0

.Louter:
	vxorpd	%ymm0, %ymm0, %ymm0	# dot-product accumulator = 0
	vbroadcastsd (%r8,%r11), %ymm3	# ymm3 = y_2[i] in all lanes
	xor	%eax, %eax		# rax = j*8 = 0

	# Vector inner loop: 4 columns of the row per iteration.
.Lvec:
	cmp	%r10, %rax
	jae	.Lred
	vmovupd	(%r9,%rax), %ymm1	# ymm1 = A[i][j..j+3]
	vmulpd	(%rcx,%rax), %ymm1, %ymm2 # ymm2 = A chunk * y_1[j..j+3]
	vaddpd	%ymm2, %ymm0, %ymm0	# accumulate dot product
	vmulpd	%ymm3, %ymm1, %ymm1	# ymm1 = A chunk * y_2[i]
	vaddpd	(%rdx,%rax), %ymm1, %ymm1 # add x2[j..j+3]
	vmovupd	%ymm1, (%rdx,%rax)	# store x2[j..j+3]
	add	$32, %rax
	jmp	.Lvec

	# Reduce the four lanes of ymm0 to one scalar in xmm0.
.Lred:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# low lane now holds lane0+lane2
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low = full vector sum

	# Scalar tail loop: remaining n mod 4 columns.
.Ltail:
	cmp	%rdi, %rax
	jae	.Lrowend
	vmovsd	(%r9,%rax), %xmm1	# xmm1 = A[i][j]
	vmulsd	(%rcx,%rax), %xmm1, %xmm2 # xmm2 = A[i][j] * y_1[j]
	vaddsd	%xmm2, %xmm0, %xmm0	# accumulate dot product
	vmulsd	%xmm3, %xmm1, %xmm1	# xmm1 = A[i][j] * y_2[i]
	vaddsd	(%rdx,%rax), %xmm1, %xmm1 # add x2[j]
	vmovsd	%xmm1, (%rdx,%rax)	# store x2[j]
	add	$8, %rax
	jmp	.Ltail

.Lrowend:
	vaddsd	(%rsi,%r11), %xmm0, %xmm0 # add x1[i]
	vmovsd	%xmm0, (%rsi,%r11)	# store x1[i]
	add	%rdi, %r9		# advance to next row of A
	add	$8, %r11		# i++
	cmp	%rdi, %r11
	jb	.Louter

	vzeroupper
	ret

	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
