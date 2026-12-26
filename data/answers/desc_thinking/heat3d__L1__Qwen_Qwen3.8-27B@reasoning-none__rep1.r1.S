	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%r9
	push	%r8
	push	%rbx
	push	%rsi

	mov	%rdi, %r12		# tsteps
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# A
	mov	%rcx, %r15		# B

	test	%r12, %r12
	jle	.Ldone

	# r8 = n*n (plane size)
	mov	%r13, %rax
	imul	%r13, %rax
	mov	%rax, %r8

	# r9 = n-1
	mov	%r13, %r9
	dec	%r9

.Louter:
	# Pass 1: src=A (r14), dst=B (r15)
	mov	$1, %rcx
.Lp1_i:
	cmp	%r9, %rcx
	jge	.Lp1_done

	mov	%rcx, %rax
	imul	%r8, %rax
	lea	(%r14, %rax), %r10	# A + i*n*n
	lea	(%r15, %rax), %r11	# B + i*n*n

	mov	$1, %rdx
.Lp1_j:
	cmp	%r9, %rdx
	jge	.Lp1_j_done

	mov	%rdx, %rax
	imul	%r13, %rax
	lea	(%r10, %rax), %rbx	# A + (i*n+j)*n
	lea	(%r11, %rax), %rsi	# B + (i*n+j)*n

	mov	$1, %rax
.Lp1_k:
	cmp	%r9, %rax
	jge	.Lp1_k_done

	# rax = k
	lea	(%rbx, %rax, 8), %r10	# &A[i][j][k]
	lea	(%rsi, %rax, 8), %r11	# &B[i][j][k]

	# a = A[i][j][k]
	movsd	(%r10), %xmm0

	# i-axis neighbors
	movsd	(%r10, %r8), %xmm1	# A[i+1][j][k]
	mov	%r10, %r12
	sub	%r8, %r12		# r12 = &A[i][j][k] - n*n
	movsd	(%r12), %xmm2	# A[i-1][j][k]
	addsd	%xmm2, %xmm1	# xmm1 = A[i+1] + A[i-1]

	# j-axis neighbors
	movsd	(%r10, %r13), %xmm3	# A[i][j+1][k]
	mov	%r10, %r12
	sub	%r13, %r12		# r12 = &A[i][j][k] - n
	movsd	(%r12), %xmm4	# A[i][j-1][k]
	addsd	%xmm4, %xmm3	# xmm3 = A[j+1] + A[j-1]

	# k-axis neighbors
	movsd	(%r10, 8), %xmm4	# A[i][j][k+1]
	mov	%r10, %r12
	dec	%r12
	shl	$3, %r12		# r12 = &A[i][j][k] - 8 (subtract one double)
	movsd	(%r12), %xmm5	# A[i][j][k-1]
	addsd	%xmm5, %xmm4	# xmm4 = A[k+1] + A[k-1]

	# sum = xmm1 + xmm3 + xmm4 + 4*a  (since 0.125 * (sum - 2a - 2a - 2a) = 0.125*(sum - 6a) + a = 0.125*sum - 0.75a + a = 0.125*sum + 0.25a)
	# Let me recompute:
	# B = A + 0.125*(A[i+1]-2A[i]+A[i-1]) + 0.125*(A[j+1]-2A[j]+A[j-1]) + 0.125*(A[k+1]-2A[k]+A[k-1])
	# = A + 0.125*(A[i+1]+A[i-1] - 2A) + 0.125*(A[j+1]+A[j-1] - 2A) + 0.125*(A[k+1]+A[k-1] - 2A)
	# = A + 0.125*(sum_neighbors - 6*A)
	# = A - 0.75*A + 0.125*sum_neighbors
	# = 0.25*A + 0.125*sum_neighbors
	# where sum_neighbors = A[i+1]+A[i-1] + A[j+1]+A[j-1] + A[k+1]+A[k-1]

	# sum_neighbors = xmm1 + xmm3 + xmm4
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1	# xmm1 = sum_neighbors

	# result = 0.25 * A + 0.125 * sum_neighbors
	# = 0.125 * (2*A + sum_neighbors)
	movsd	%xmm0, %xmm3
	addsd	%xmm0, %xmm3	# xmm3 = 2*A
	addsd	%xmm1, %xmm3	# xmm3 = 2*A + sum_neighbors
	movsd	.LC0125(%rip), %xmm4
	mulsd	%xmm3, %xmm4	# xmm4 = 0.125 * (2*A + sum_neighbors)

	movsd	%xmm4, (%r11)	# B[i][j][k] = result

	inc	%rax
	jmp	.Lp1_k

.Lp1_k_done:
	inc	%rdx
	jmp	.Lp1_j

.Lp1_j_done:
	inc	%rcx
	jmp	.Lp1_i

.Lp1_done:
	# Pass 2: src=B (r15), dst=A (r14)
	mov	$1, %rcx
.Lp2_i:
	cmp	%r9, %rcx
	jge	.Lp2_done

	mov	%rcx, %rax
	imul	%r8, %rax
	lea	(%r15, %rax), %r10	# B + i*n*n
	lea	(%r14, %rax), %r11	# A + i*n*n

	mov	$1, %rdx
.Lp2_j:
	cmp	%r9, %rdx
	jge	.Lp2_j_done

	mov	%rdx, %rax
	imul	%r13, %rax
	lea	(%r10, %rax), %rbx	# B + (i*n+j)*n
	lea	(%r11, %rax), %rsi	# A + (i*n+j)*n

	mov	$1, %rax
.Lp2_k:
	cmp	%r9, %rax
	jge	.Lp2_k_done

	# rax = k
	lea	(%rbx, %rax, 8), %r10	# &B[i][j][k]
	lea	(%rsi, %rax, 8), %r11	# &A[i][j][k]

	# a = B[i][j][k]
	movsd	(%r10), %xmm0

	# i-axis neighbors
	movsd	(%r10, %r8), %xmm1	# B[i+1][j][k]
	mov	%r10, %r12
	sub	%r8, %r12		# r12 = &B[i][j][k] - n*n
	movsd	(%r12), %xmm2	# B[i-1][j][k]
	addsd	%xmm2, %xmm1	# xmm1 = B[i+1] + B[i-1]

	# j-axis neighbors
	movsd	(%r10, %r13), %xmm3	# B[i][j+1][k]
	mov	%r10, %r12
	sub	%r13, %r12		# r12 = &B[i][j][k] - n
	movsd	(%r12), %xmm4	# B[i][j-1][k]
	addsd	%xmm4, %xmm3	# xmm3 = B[j+1] + B[j-1]

	# k-axis neighbors
	movsd	(%r10, 8), %xmm4	# B[i][j][k+1]
	mov	%r10, %r12
	dec	%r12
	shl	$3, %r12		# r12 = &B[i][j][k] - 8 (subtract one double)
	movsd	(%r12), %xmm5	# B[i][j][k-1]
	addsd	%xmm5, %xmm4	# xmm4 = B[k+1] + B[k-1]

	# sum_neighbors = xmm1 + xmm3 + xmm4
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1	# xmm1 = sum_neighbors

	# result = 0.25 * B + 0.125 * sum_neighbors
	# = 0.125 * (2*B + sum_neighbors)
	movsd	%xmm0, %xmm3
	addsd	%xmm0, %xmm3	# xmm3 = 2*B
	addsd	%xmm1, %xmm3	# xmm3 = 2*B + sum_neighbors
	movsd	.LC0125(%rip), %xmm4
	mulsd	%xmm3, %xmm4	# xmm4 = 0.125 * (2*B + sum_neighbors)

	movsd	%xmm4, (%r11)	# A[i][j][k] = result

	inc	%rax
	jmp	.Lp2_k

.Lp2_k_done:
	inc	%rdx
	jmp	.Lp2_j

.Lp2_j_done:
	inc	%rcx
	jmp	.Lp2_i

.Lp2_done:

	dec	%r12
	jg	.Louter

.Ldone:
	pop	%rsi
	pop	%rbx
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	pop	%rbp
	ret

	.size	heat3d, .-heat3d
	.section	.rodata
	.align 8
.LC0125:
	.quad	0.125
	.section	.note.GNU-stack,"",@progbits
