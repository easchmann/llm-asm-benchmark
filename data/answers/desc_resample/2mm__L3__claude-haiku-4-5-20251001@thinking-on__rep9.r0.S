.globl mm2

mm2:
	push r12
	push r13
	push r14
	push r15
	
	# Arguments:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# xmm0 = alpha
	# xmm1 = beta
	# r8 = tmp pointer
	# r9 = A pointer
	# [rsp + 40] = B pointer
	# [rsp + 48] = C pointer
	# [rsp + 56] = D pointer
	
	mov r10, [rsp + 40]  # B pointer
	mov r11, [rsp + 48]  # C pointer
	mov r12, [rsp + 56]  # D pointer
	
	# Phase 1: Compute tmp = alpha * A * B
	# tmp is ni x nj; for each (i,j): tmp[i*nj+j] = sum_k(alpha*A[i*nk+k]*B[k*nj+j])
	
	xor r13, r13         # i = 0
.loop_i1:
	cmp r13, rdi
	jge .end_phase1
	
	xor r14, r14         # j = 0
.loop_j1:
	cmp r14, rsi
	jge .next_i1
	
	xorpd xmm2, xmm2     # sum = 0
	xor r15, r15         # k = 0
	
.loop_k1:
	cmp r15, rdx
	jge .store_tmp
	
	# Load A[i*nk + k]
	mov rax, r13
	imul rax, rdx
	add rax, r15
	movsd xmm3, [r9 + rax*8]
	
	# Load B[k*nj + j]
	mov rax, r15
	imul rax, rsi
	add rax, r14
	movsd xmm4, [r10 + rax*8]
	
	# sum += alpha * A[i*nk+k] * B[k*nj+j]
	mulsd xmm3, xmm0
	mulsd xmm3, xmm4
	addsd xmm2, xmm3
	
	inc r15
	jmp .loop_k1
	
.store_tmp:
	# Store tmp[i*nj + j] = xmm2
	mov rax, r13
	imul rax, rsi
	add rax, r14
	movsd [r8 + rax*8], xmm2
	
	inc r14
	jmp .loop_j1
	
.next_i1:
	inc r13
	jmp .loop_i1
	
.end_phase1:
	# Phase 2: Compute D = beta * D + tmp * C
	# D is ni x nl; for each (i,l): D[i*nl+l] = beta*D[i*nl+l] + sum_j(tmp[i*nj+j]*C[j*nl+l])
	
	xor r13, r13         # i = 0
.loop_i2:
	cmp r13, rdi
	jge .end_phase2
	
	xor r14, r14         # l = 0
.loop_l:
	cmp r14, rcx
	jge .next_i2
	
	# Load and scale D[i*nl + l]
	mov rax, r13
	imul rax, rcx
	add rax, r14
	movsd xmm2, [r12 + rax*8]
	mulsd xmm2, xmm1
	
	# Add sum of tmp[i*nj+j] * C[j*nl+l] for all j
	xor r15, r15         # j = 0
	
.loop_j2:
	cmp r15, rsi
	jge .store_d
	
	# Load tmp[i*nj + j]
	mov rax, r13
	imul rax, rsi
	add rax, r15
	movsd xmm3, [r8 + rax*8]
	
	# Load C[j*nl + l]
	mov rax, r15
	imul rax, rcx
	add rax, r14
	movsd xmm4, [r11 + rax*8]
	
	# xmm2 += tmp[i*nj+j] * C[j*nl+l]
	mulsd xmm3, xmm4
	addsd xmm2, xmm3
	
	inc r15
	jmp .loop_j2
	
.store_d:
	# Store D[i*nl + l] = xmm2
	mov rax, r13
	imul rax, rcx
	add rax, r14
	movsd [r12 + rax*8], xmm2
	
	inc r14
	jmp .loop_l
	
.next_i2:
	inc r13
	jmp .loop_i2
	
.end_phase2:
	pop r15
	pop r14
	pop r13
	pop r12
	ret
