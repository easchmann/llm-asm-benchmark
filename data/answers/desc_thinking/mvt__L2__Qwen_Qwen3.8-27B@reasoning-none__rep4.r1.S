	.text
	.globl mvt
	.type mvt, @function
mvt:
	pushq  %rbp
	movq   %rsp, %rbp
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r10
	pushq  %r11

	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	movq   %rdi, %r12   # n
	movq   %rsi, %r13   # x1
	movq   %rdx, %r14   # x2
	movq   %rcx, %r15   # y_1
	# r8 = y_2, r9 = A

	movq   $0, %rax

.Louter:
	cmpq   %r12, %rax
	jge    .Ldone

	movq   %rax, %r10   # i

	# Compute x1[i] += dot(A[i][*], y_1)
	# A row i starts at A + i*n, we need dot with y_1[0..n-1]
	movq   %r12, %rcx       # counter for inner loop
	movq   $0, %rdi          # j
	movapd %xmm0, %xmm0     # accumulate sum

.Lx1_dot:
	testq  %rcx, %rcx
	jle    .Lx1_dot_done

	# A[i][j] is at A + i*n + j
	movq   %r10, %r11
	imulq  %r12, %r11
	addq   %rdi, %r11
	addq   %r9, %r11         # &A[i*n + j]

	movsd  (%r11), %xmm1
	movsd  (%r15, %rdi, 8), %xmm2
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm0

	incq   %rdi
	decq   %rcx
	jmp    .Lx1_dot

.Lx1_dot_done:
	# x1[i] += sum
	addsd  (%r13, %rax, 8), %xmm0
	movsd  %xmm0, (%r13, %rax, 8)

	# Compute x2[i] += dot(A[*][i], y_2)
	# A[j][i] is at A + j*n + i, so we iterate j from 0 to n-1
	movq   %r12, %rcx       # counter for inner loop
	movq   $0, %rdi          # j (row index)
	movapd %xmm0, %xmm0     # accumulate sum

.Lx2_dot:
	testq  %rcx, %rcx
	jle    .Lx2_dot_done

	# A[j][i] is at A + j*n + i
	movq   %rdi, %r11
	imulq  %r12, %r11
	addq   %r10, %r11
	addq   %r9, %r11         # &A[j*n + i]

	movsd  (%r11), %xmm1
	movsd  (%r8, %rdi, 8), %xmm2
	mulpd  %xmm2, %xmm1
	addpd  %xmm1, %xmm0

	incq   %rdi
	decq   %rcx
	jmp    .Lx2_dot

.Lx2_dot_done:
	# x2[i] += sum
	addsd  (%r14, %rax, 8), %xmm0
	movsd  %xmm0, (%r14, %rax, 8)

	incq   %rax
	jmp    .Louter

.Ldone:
	popq   %r11
	popq   %r10
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	popq   %rbp
	ret

	.size mvt, .-mvt
