.globl gemm
gemm:
	# System V AMD64 ABI calling convention:
	# rdi = ni (rows in C)
	# rsi = nj (columns in C)
	# rdx = nk (columns in A / rows in B)
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = C (output matrix)
	# r8 = A (input matrix)
	# r9 = B (input matrix)
	
	pushq %rbx
	pushq %r12
	pushq %r13
	
	movq %rdi, %r12		# r12 = ni
	movq %rsi, %r13		# r13 = nj
	
	xorq %rbx, %rbx		# rbx = i = 0
	
.Lloop_i:
	cmpq %r12, %rbx
	jge .Ldone
	
	# First pass: scale C[i][:] by beta
	xorq %r10, %r10		# r10 = j = 0
	
.Lloop_scale:
	cmpq %r13, %r10
	jge .Lscale_done
	
	# Compute linear index for C[i][j]
	movq %rbx, %rax
	imulq %r13, %rax
	addq %r10, %rax
	
	# Load, multiply by beta, store back
	movsd (%rcx,%rax,8), %xmm2
	mulsd %xmm1, %xmm2
	movsd %xmm2, (%rcx,%rax,8)
	
	incq %r10
	jmp .Lloop_scale
	
.Lscale_done:
	# Second pass: accumulate A[i][:] * B[:][:] into C[i][:]
	xorq %r11, %r11		# r11 = k = 0
	
.Lloop_k:
	cmpq %rdx, %r11
	jge .Lk_done
	
	# Load A[i][k] and multiply by alpha
	movq %rbx, %rax
	imulq %rdx, %rax
	addq %r11, %rax
	movsd (%r8,%rax,8), %xmm2
	mulsd %xmm0, %xmm2	# xmm2 = alpha * A[i][k]
	
	# Inner loop over j
	xorq %rsi, %rsi		# rsi = j = 0
	
.Lloop_j:
	cmpq %r13, %rsi
	jge .Lj_done
	
	# Load C[i][j]
	movq %rbx, %rax
	imulq %r13, %rax
	addq %rsi, %rax
	movsd (%rcx,%rax,8), %xmm3
	
	# Load B[k][j]
	movq %r11, %rdi
	imulq %r13, %rdi
	addq %rsi, %rdi
	movsd (%r9,%rdi,8), %xmm4
	
	# C[i][j] += alpha * A[i][k] * B[k][j]
	mulsd %xmm2, %xmm4
	addsd %xmm4, %xmm3
	
	# Store C[i][j]
	movsd %xmm3, (%rcx,%rax,8)
	
	incq %rsi
	jmp .Lloop_j
	
.Lj_done:
	incq %r11
	jmp .Lloop_k
	
.Lk_done:
	incq %rbx
	jmp .Lloop_i
	
.Ldone:
	popq %r13
	popq %r12
	popq %rbx
	ret
