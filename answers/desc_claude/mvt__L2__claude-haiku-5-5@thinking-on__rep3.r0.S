	.text
	.globl mvt
	.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Uses only caller-saved registers plus rbx and r12, which are saved and restored.

mvt:
	push	%rbx
	push	%r12

	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdi, %rbx
	and	$-2, %rbx		# rbx = n rounded down to an even count
	lea	(,%rdi,8), %r12		# r12 = row stride in bytes (n*8)

	# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]
	xor	%r10, %r10		# i = 0
.Lrow1:
	cmp	%rdi, %r10
	jge	.Lpart2
	xorpd	%xmm0, %xmm0		# packed accumulator
	xor	%r11, %r11		# j = 0
.Lin1:
	cmp	%rbx, %r11
	jge	.Lin1_tail
	movupd	(%r9,%r11,8), %xmm1
	movupd	(%rcx,%r11,8), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	add	$2, %r11
	jmp	.Lin1
.Lin1_tail:
	movapd	%xmm0, %xmm1
	unpckhpd %xmm1, %xmm1		# xmm1.low = high lane of xmm0
	addsd	%xmm1, %xmm0		# xmm0.low = sum of both lanes
	cmp	%rdi, %r11
	jge	.Lin1_store
	movsd	(%r9,%r11,8), %xmm1	# odd n: one leftover element
	mulsd	(%rcx,%r11,8), %xmm1
	addsd	%xmm1, %xmm0
.Lin1_store:
	addsd	(%rsi,%r10,8), %xmm0
	movsd	%xmm0, (%rsi,%r10,8)
	add	%r12, %r9		# next row of A
	inc	%r10
	jmp	.Lrow1

	# Part 2: x2[j] += sum_i A[i*n+j] * y_2[i]
	# Rewind r9 to the start of A (it advanced n rows in part 1).
.Lpart2:
	mov	%r12, %rax
	imul	%rdi, %rax		# n*n*8 bytes
	sub	%rax, %r9
	xor	%r10, %r10		# i = 0
.Lrow2:
	cmp	%rdi, %r10
	jge	.Ldone
	movsd	(%r8,%r10,8), %xmm0	# s = y_2[i]
	unpcklpd %xmm0, %xmm0		# broadcast s to both lanes
	xor	%r11, %r11		# j = 0
.Lin2:
	cmp	%rbx, %r11
	jge	.Lin2_tail
	movupd	(%r9,%r11,8), %xmm1	# A[i][j..j+1]
	mulpd	%xmm0, %xmm1
	movupd	(%rdx,%r11,8), %xmm2	# x2[j..j+1]
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rdx,%r11,8)
	add	$2, %r11
	jmp	.Lin2
.Lin2_tail:
	cmp	%rdi, %r11
	jge	.Lin2_end
	movsd	(%r9,%r11,8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	(%rdx,%r11,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rdx,%r11,8)
.Lin2_end:
	add	%r12, %r9
	inc	%r10
	jmp	.Lrow2

.Ldone:
	pop	%r12
	pop	%rbx
	ret

	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
