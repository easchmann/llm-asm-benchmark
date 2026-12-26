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
	
	# Save arguments to callee-saved regs / local
	movq	%rdi, %r12      # n
	movq	%rsi, %r13      # x1
	movq	%rdx, %r14      # x2
	movq	%rcx, %r15      # y_1
	# y_2 and A are in r8, r9 but we need them later; reload from stack if needed
	# Actually r8 and r9 are caller-saved, we can't rely on them after calling.
	# But we don't call any functions, so r8 and r9 remain valid throughout.
	# Let's just use them directly.
	
	# Loop over i from 0 to n-1
	movq	$0, %rax        # i = 0
	
.Louter:
	cmpq	%r12, %rax
	jge	.Ldone
	
	# Compute x1[i] += sum_j A[i*n+j] * y_1[j]
	# Sum for x1
	movsd	(%r13,%rax,8), %xmm0   # x1[i]
	pxor	%xmm1, %xmm1            # accumulator for sum (as double)
	
	movq	%r12, %rcx              # j = 0
	movq	%rax, %rdx              # i for address calc
	# A[i*n + j] = A[r12*rax + rcx]
	# We can use lea or compute index
	
	movq	%r12, %rsi              # n
	mulq	%rax, %rsi              # rsi = i * n
	# A_base = A + i*n
	movq	%r9, %rdx
	addq	%rsi, %rdx              # rdx = &A[i*n + 0]
	
	movq	%r15, %rcx              # rcx = y_1 pointer
	
.Linner1:
	cmpq	%r12, %rax              # Wait, we need j from 0 to n-1
	# Let me redo the inner loop properly
	
	# Actually let me restructure. I'll use separate registers.
.Louter2:
	cmpq	%r12, %rax
	jge	.Ldone2
	
	# i = %rax
	# Compute row i of A
	# A_row_base = A + i * n
	movq	%r12, %rcx
	mulq	%rax, %rcx              # rcx = i * n
	movq	%r9, %rdx
	addq	%rcx, %rdx              # rdx = &A[i*n + 0]
	
	# x1[i] += dot(A_row_i, y_1)
	movsd	(%r13,%rax,8), %xmm0   # x1[i]
	pxor	%xmm1, %xmm1
	
	movq	$0, %rcx                # j = 0
	movq	%r15, %r8_save         # save y_1? No, r15 has y_1
	# r15 = y_1, rdx = A_row_i
	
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
	# A[j*n + i] where i = %rax, n = %r12
	
.Ldot2:
	cmpq	%r12, %rcx
	jge	.Ldot2_done
	
	# Compute index = j * n + i
	movq	%r12, %rdx
	mulq	%rcx, %rdx              # rdx = j * n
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
	jmp	.Louter2
	
.Ldone2:
.Ldone:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popq	%rbp
	ret
	
	.size mvt, .-mvt
