	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = x1 (double *)
	# %rdx = x2 (double *)
	# %rcx = y_1 (const double *)
	# %r8  = y_2 (const double *)
	# %r9  = A (const double *)
	
	# We compute:
	# x1[i] += sum_j A[i*n+j] * y_1[j]
	# x2[i] += sum_j A[j*n+i] * y_2[j]  (i.e., A^T * y_2)
	
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Save arguments to callee-saved regs
	movq	%rdi, %r12      # n
	movq	%rsi, %r13      # x1
	movq	%rdx, %r14      # x2
	movq	%rcx, %r15      # y_1
	# r8 = y_2, r9 = A (caller-saved, but no calls, so safe)
	
	# Loop over i from 0 to n-1
	movq	$0, %rax        # i = 0
	
.Louter:
	cmpq	%r12, %rax
	jge	.Ldone
	
	# i = %rax
	# Compute x1[i] += dot(A_row_i, y_1)
	# A_row_i = A + i * n
	movq	%r12, %rcx
	imulq	%rax, %rcx              # rcx = i * n
	movq	%r9, %rdx
	addq	%rcx, %rdx              # rdx = &A[i*n + 0]
	
	# x1[i] += sum_j A[i*n+j] * y_1[j]
	movsd	(%r13,%rax,8), %xmm0   # x1[i]
	pxor	%xmm1, %xmm1            # accumulator
	
	movq	$0, %rcx                # j = 0
	movq	%r15, %rbx             # rbx = y_1 (save, since r15 might be overwritten? No, r15 is callee-saved, we can use it directly)
	# Actually r15 = y_1, let's use it directly
	
.Ldot1:
	cmpq	%r12, %rcx
	jge	.Ldot1_done
	
	# Load A[i*n + j]
	movsd	(%rdx,%rcx,8), %xmm2   # A[i*n+j]
	mulsd	(%r15,%rcx,8), %xmm2   # * y_1[j]
	addsd	%xmm2, %xmm1
	
	addq	$1, %rcx
	jmp	.Ldot1
	
.Ldot1_done:
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r13,%rax,8)   # store back to x1[i]
	
	# Now compute x2[i] += dot(A^T row i, y_2) = sum_j A[j*n + i] * y_2[j]
	movsd	(%r14,%rax,8), %xmm0   # x2[i]
	pxor	%xmm1, %xmm1
	
	movq	$0, %rcx                # j = 0
	# A[j*n + i] where i = %rax, n = %r12, y_2 = %r8
	
.Ldot2:
	cmpq	%r12, %rcx
	jge	.Ldot2_done
	
	# Compute index = j * n + i
	movq	%r12, %rdx
	imulq	%rcx, %rdx              # rdx = j * n
	addq	%rax, %rdx              # rdx = j * n + i
	movsd	(%r9,%rdx,8), %xmm2    # A[j*n+i]
	mulsd	(%r8,%rcx,8), %xmm2    # * y_2[j]
	addsd	%xmm2, %xmm1
	
	addq	$1, %rcx
	jmp	.Ldot2
	
.Ldot2_done:
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%r14,%rax,8)   # store back to x2[i]
	
	addq	$1, %rax
	jmp	.Louter
	
.Ldone:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popq	%rbp
	ret
	
	.size mvt, .-mvt
