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
	
	push rbx
	push r12
	push r13
	
	mov r12, rdi		# r12 = ni
	mov r13, rsi		# r13 = nj
	
	xor rbx, rbx		# rbx = i = 0
	
.Lloop_i:
	cmp rbx, r12
	jge .Ldone
	
	# First pass: scale C[i][:] by beta
	xor r10, r10		# r10 = j = 0
	
.Lloop_scale:
	cmp r10, r13
	jge .Lscale_done
	
	# Compute linear index for C[i][j]
	mov rax, rbx
	imul rax, r13
	add rax, r10
	
	# Load, multiply by beta, store back
	movsd xmm2, [rcx + rax*8]
	mulsd xmm2, xmm1
	movsd [rcx + rax*8], xmm2
	
	inc r10
	jmp .Lloop_scale
	
.Lscale_done:
	# Second pass: accumulate A[i][:] * B[:][:] into C[i][:]
	xor r11, r11		# r11 = k = 0
	
.Lloop_k:
	cmp r11, rdx
	jge .Lk_done
	
	# Load A[i][k] and multiply by alpha
	mov rax, rbx
	imul rax, rdx
	add rax, r11
	movsd xmm2, [r8 + rax*8]
	mulsd xmm2, xmm0	# xmm2 = alpha * A[i][k]
	
	# Inner loop over j
	xor rsi, rsi		# rsi = j = 0
	
.Lloop_j:
	cmp rsi, r13
	jge .Lj_done
	
	# Load C[i][j]
	mov rax, rbx
	imul rax, r13
	add rax, rsi
	movsd xmm3, [rcx + rax*8]
	
	# Load B[k][j]
	mov rdi, r11
	imul rdi, r13
	add rdi, rsi
	movsd xmm4, [r9 + rdi*8]
	
	# C[i][j] += alpha * A[i][k] * B[k][j]
	mulsd xmm4, xmm2
	addsd xmm3, xmm4
	
	# Store C[i][j]
	movsd [rcx + rax*8], xmm3
	
	inc rsi
	jmp .Lloop_j
	
.Lj_done:
	inc r11
	jmp .Lloop_k
	
.Lk_done:
	inc rbx
	jmp .Lloop_i
	
.Ldone:
	pop r13
	pop r12
	pop rbx
	ret
