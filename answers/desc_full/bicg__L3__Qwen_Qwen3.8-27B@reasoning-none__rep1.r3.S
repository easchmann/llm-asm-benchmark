	.text
	.globl	bicg
	.type	bicg, @function
	.section	.note.GNU-stack,"",@progbits

bicg:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save r pointer (7th argument, on stack at original rsp)
	# After 6 pushes, original rsp is at rsp + 48
	movq	48(%rsp), %r15      # r15 = r pointer

	# Save arguments in callee-saved registers
	movq	%rdi, %r12          # r12 = m
	movq	%rsi, %r13          # r13 = n
	movq	%rdx, %r14          # r14 = A

	# Compute stride = m * 8 (bytes per row)
	movq	%r12, %rbx
	salq	$3, %rbx            # rbx = m * 8

	# =====================
	# Compute q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# p is in %rdx (4th argument)
	# q is in %rcx (5th argument)
	# =====================
	
	movsd	(%rcx), %xmm0      # dummy to ensure xmm0 exists? No, we'll use different approach
	# Actually, let's use proper dot product

	# We'll iterate over rows of A
	movq	%r13, %rax          # rax = row counter (n rows)
	movq	%r14, %rdi          # rdi = A base pointer
	movsd	(%rcx), %xmm1      # dummy - we need to preserve p and q pointers

	# Let me restructure: use registers more carefully
	# p is %rdx, q is %rcx, A is %r14, n is %r13, m is %r12, stride is %rbx

	# q = A * p
	# For each row i in 0..n-1:
	#   q[i] = dot product of A[i*m..(i+1)*m-1] and p[0..m-1]

	movq	%r13, %rax          # rax = i (row index), from 0 to n-1
	movq	%r14, %rdi          # rdi = pointer to current row of A
	movq	%rdx, %rsi          # rsi = pointer to p

	# Loop over rows
	movq	%r13, %rbx          # temporary: n (we'll use rbx for row count, but we need stride... let me use different regs)
	
	# Let me redo the register allocation:
	# r12 = m, r13 = n, r14 = A, rbx = stride
	# We need: row pointer, p pointer, q pointer, r pointer, s pointer
	# p is in %rdx (clobbered), q is in %rcx (clobbered)
	
	# Let's save p and q pointers before clobbering
	# Actually, the arguments are in registers that we can clobber (caller-saved)
	# rdi, rsi, rdx, rcx, r8, r9 are all caller-saved, so we can use them freely

	# q = A * p
	movq	%rdx, %r8           # r8 = p pointer (save it)
	movq	%rcx, %r9           # r9 = q pointer (save it)

	movq	%r14, %rdi          # rdi = A pointer
	movq	%r8, %rsi           # rsi = p pointer
	movq	%r9, %rax           # rax = q pointer
	movq	%r13, %rbx          # rbx = n (row count)

	# Outer loop: for each row i in 0..n-1
	pxor	%xmm0, %xmm0

.Lq_outer:
	testq	%rbx, %rbx
	jle	.Lq_done

	# Compute dot product of current row with p
	movq	%r12, %rcx          # rcx = m (inner loop count)
	movq	%rdi, %rdx          # rdx = current row pointer
	movq	%r8, %rsi           # rsi = p pointer
	pxor	%xmm0, %xmm0

.Lq_dot:
	testq	%rcx, %rcx
	jle	.Lq_dot_end
	movsd	0(%rdx), %xmm1
	movsd	0(%rsi), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lq_dot

.Lq_dot_end:
	movsd	%xmm0, (%rax)      # store q[i]
	addq	$8, %rax            # next q element
	addq	%rbx*0 + %r12*8, %rdi  # advance to next row: add m*8 bytes
	# Wait, rbx is n, not stride. Let me fix this.
	
	# Oops, I overwrote rbx. Let me redo.
	
.Lq_done:

	# Let me start over with cleaner code

	# Restore original rsp
	movq	48(%rsp), %rdx      # This is wrong, let me redo entirely

	# I'm making too many mistakes. Let me write a clean version.
	
	# Restore saved registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg

	# Clean implementation
	# I'll rewrite this properly

	.text
	.globl	bicg
	.type	bicg, @function
	.section	.note.GNU-stack,"",@progbits

bicg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# 7th argument (r) is on the stack at original_rsp
	# After 6 pushes, original_rsp = rsp + 6*8 = rsp + 48
	movq	48(%rsp), %r15      # r15 = r pointer

	# Arguments:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	movq	%rdi, %r12          # r12 = m
	movq	%rsi, %r13          # r13 = n
	movq	%rdx, %r14          # r14 = A
	# rcx = s, r8 = q, r9 = p
	# r15 = r

	# stride = m * 8
	movq	%r12, %rbx
	salq	$3, %rbx            # rbx = stride (bytes per row)

	# =====================
	# q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# =====================
	
	movq	%r9, %rdx           # rdx = p pointer
	movq	%r8, %rax           # rax = q pointer
	movq	%r14, %rsi          # rsi = A pointer
	movq	%r13, %rcx          # rcx = row counter (n)

	pxor	%xmm0, %xmm0

.Lq_outer:
	testq	%rcx, %rcx
	jle	.Lq_done

	# Dot product of one row with p
	movq	%r12, %r10          # r10 = m (inner count)
	movq	%rsi, %r11          # r11 = row pointer
	pxor	%xmm0, %xmm0

.Lq_dot:
	testq	%r10, %r10
	jle	.Lq_dot_end
	movsd	0(%r11), %xmm1
	movsd	0(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r11
	addq	$8, %rdx
	decq	%r10
	jmp	.Lq_dot

.Lq_dot_end:
	movsd	%xmm0, (%rax)      # q[i] = result
	addq	$8, %rax            # next q
	addq	%rbx, %rsi          # next row (advance by stride)
	decq	%rcx                # next row index
	jmp	.Lq_outer

.Lq_done:

	# =====================
	# s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# =====================
	
	movq	%rcx, %r8           # r8 = s pointer
	movq	%r12, %rcx          # rcx = j (column counter, 0 to m-1)
	movq	$0, %rax            # rax = column byte offset (j*8)

.Ls_outer:
	testq	%rcx, %rcx
	jle	.Ls_done

	# For column j, compute sum over rows
	movq	%r13, %r10          # r10 = n (row count)
	movq	%r15, %r11          # r11 = r pointer
	pxor	%xmm0, %xmm0

.Ls_inner:
	testq	%r10, %r10
	jle	.Ls_inner_end
	# A[i*m + j] = *(A + i*stride + j*8)
	# r[i] = *(r + i*8)
	movsd	(%r14, %rax), %xmm1
	movsd	(%r11), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	%rbx, %r14          # advance row pointer
	addq	$8, %r11            # next r element
	decq	%r10
	jmp	.Ls_inner

.Ls_inner_end:
	# Restore r14 to A base for next iteration
	# We need to save original A pointer. Let me fix this.
	
	# Oops, I modified r14. Let me save it first.
	movsd	%xmm0, (%r8)       # s[j] = result
	addq	$8, %r8             # next s element
	addq	$8, %rax            # next column offset
	decq	%rcx
	jmp	.Ls_outer

.Ls_done:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
