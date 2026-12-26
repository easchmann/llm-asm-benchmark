	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp

	# Load r pointer (7th argument) from stack
	# After 8 pushes, original rsp is at rbp+64
	# The 7th argument was at original rsp+0
	movq	64(%rbp), %r15    # r15 = r pointer

	# Save arguments in callee-saved registers
	movq	%rdi, %r12       # r12 = m
	movq	%rsi, %r13       # r13 = n
	movq	%rdx, %r14       # r14 = A
	movq	%rcx, %r11       # r11 = s
	movq	%rdx, %r10       # r10 = A (temp, will be overwritten)
	movq	%r8, %rax        # rax = q
	movq	%r9, %rdx        # rdx = p

	# Compute stride = m * 8 (bytes per row)
	movq	%r12, %rbx
	salq	$3, %rbx          # rbx = m * 8

	# =====================
	# Compute q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# =====================
	
	movq	%r14, %r10        # r10 = A (row pointer)
	movq	%rax, %rax        # rax = q (output pointer) [already set]
	movq	%r13, %r13        # r13 = n (rows remaining)

.Lq_outer:
	testq	%r13, %r13
	jle	.Lq_done

	# Dot product of row at r10 with p at rdx, length m
	movq	%r12, %rsi        # rsi = m (inner loop count)
	movq	%r10, %rdi        # rdi = row pointer
	# rdx already points to p
	pxor	%xmm0, %xmm0

.Lq_dot:
	testq	%rsi, %rsi
	jle	.Lq_dot_end
	movsd	0(%rdi), %xmm1
	movsd	0(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rsi
	jmp	.Lq_dot

.Lq_dot_end:
	movsd	%xmm0, (%rax)    # store q[i]
	addq	$8, %rax          # next q element
	addq	%rbx, %r10        # next row (advance by m*8 bytes)
	decq	%r13
	jmp	.Lq_outer

.Lq_done:

	# =====================
	# Compute s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# =====================
	
	movq	%r11, %rax        # rax = s (output pointer)
	movq	$0, %r10          # r10 = column byte offset (j*8)
	movq	%r12, %r12        # r12 = m (columns remaining)

.Ls_outer:
	testq	%r12, %r12
	jle	.Ls_done

	pxor	%xmm0, %xmm0
	movq	%r13, %rsi        # rsi = n (inner loop count)
	movq	%r15, %rdx        # rdx = r pointer
	movq	%r14, %rdi        # rdi = A base pointer

.Ls_inner:
	testq	%rsi, %rsi
	jle	.Ls_inner_end
	# A[i*m + j] is at rdi + r10 (where rdi advances by stride each iter)
	movsd	(%rdi, %r10), %xmm1
	movsd	(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%rbx, %rdi        # next row
	addq	$8, %rdx          # next r element
	decq	%rsi
	jmp	.Ls_inner

.Ls_inner_end:
	movsd	%xmm0, (%rax)    # s[j] = sum
	addq	$8, %rax          # next s element
	addq	$8, %r10          # next column offset
	decq	%r12
	jmp	.Ls_outer

.Ls_done:

	# Epilogue: restore registers and return
	movq	%rbp, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
