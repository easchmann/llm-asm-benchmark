.globl mm3

.text
mm3:
	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
	# r9 = E, [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
	
	push %rbp
	mov %rsp, %rbp
	sub $8, %rsp
	
	# Get remaining arguments from stack
	mov 16(%rbp), %r10      # A
	mov 24(%rbp), %r11      # B
	mov 32(%rbp), %r12      # F
	mov 40(%rbp), %r13      # C
	mov 48(%rbp), %r14      # D
	mov 56(%rbp), %r15      # G
	
	# Push callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	mov %r9, %rbx           # rbx = E
	
	# First compute E = A * B (ni x nk) * (nk x nj) -> (ni x nj)
	xor %r8, %r8            # i = 0
.loop_e_i:
	cmp %rdi, %r8
	jge .done_e
	
	xor %r9, %r9            # j = 0
.loop_e_j:
	cmp %rsi, %r9
	jge .next_e_i
	
	# E[i,j] = sum over k of A[i,k] * B[k,j]
	movsd $0.0, %xmm0       # sum = 0.0
	xor %rax, %rax          # k = 0
	
.loop_e_k:
	cmp %rdx, %rax
	jge .store_e
	
	# A[i,k] at (i * nk + k)
	mov %r8, %rcx
	imul %rdx, %rcx
	add %rax, %rcx
	movsd (%r10,%rcx,8), %xmm1
	
	# B[k,j] at (k * nj + j)
	mov %rax, %rcx
	imul %rsi, %rcx
	add %r9, %rcx
	movsd (%r11,%rcx,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rax
	jmp .loop_e_k
	
.store_e:
	# E[i,j] at (i * nj + j)
	mov %r8, %rcx
	imul %rsi, %rcx
	add %r9, %rcx
	movsd %xmm0, (%rbx,%rcx,8)
	
	inc %r9
	jmp .loop_e_j
	
.next_e_i:
	inc %r8
	jmp .loop_e_i
	
.done_e:
	# Now compute F = C * D (nj x nm) * (nm x nl) -> (nj x nl)
	xor %r8, %r8            # i = 0
.loop_f_i:
	cmp %rsi, %r8
	jge .done_f
	
	xor %r9, %r9            # j = 0
.loop_f_j:
	cmp %rcx, %r9
	jge .next_f_i
	
	# F[i,j] = sum over k of C[i,k] * D[k,j]
	movsd $0.0, %xmm0       # sum = 0.0
	xor %rax, %rax          # k = 0
	
.loop_f_k:
	cmp %r8d, %r8d          # Using r8 for nm parameter
	# Need to use different register for nm
	mov 48(%rbp), %r10d     # nm in r10d for now - reload
	
	mov 40(%rbp), %r10      # C
	mov 48(%rbp), %r11      # nm value
	cmp %r11, %rax
	jge .store_f
	
	# C[i,k] at (i * nm + k)
	mov %r8, %rcx
	imul %r11, %rcx
	add %rax, %rcx
	mov 40(%rbp), %r10
	movsd (%r10,%rcx,8), %xmm1
	
	# D[k,j] at (k * nl + j)
	mov %rax, %rcx
	imul 32(%rbp), %rcx     # nl at [rsp+24] relative to original rbp
	# Need to get nl properly
	mov 24(%rbp), %r10      # rbp + 24 = nl
	imul %r10, %rcx
	add %r9, %rcx
	mov 48(%rbp), %r10      # D
	movsd (%r10,%rcx,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rax
	jmp .loop_f_k
	
.store_f:
	# F[i,j] at (i * nl + j)
	mov %r8, %rcx
	mov 24(%rbp), %r10      # nl
	imul %r10, %rcx
	add %r9, %rcx
	mov %r12, %r10
	movsd %xmm0, (%r10,%rcx,8)
	
	inc %r9
	jmp .loop_f_j
	
.next_f_i:
	inc %r8
	jmp .loop_f_i
	
.done_f:
	# Finally compute G = E * F (ni x nj) * (nj x nl) -> (ni x nl)
	xor %r8, %r8            # i = 0
.loop_g_i:
	cmp %rdi, %r8
	jge .done_g
	
	xor %r9, %r9            # j = 0
.loop_g_j:
	cmp %rcx, %r9
	jge .next_g_i
	
	# G[i,j] = sum over k of E[i,k] * F[k,j]
	movsd $0.0, %xmm0       # sum = 0.0
	xor %rax, %rax          # k = 0
	
.loop_g_k:
	cmp %rsi, %rax
	jge .store_g
	
	# E[i,k] at (i * nj + k)
	mov %r8, %r10
	imul %rsi, %r10
	add %rax, %r10
	movsd (%rbx,%r10,8), %xmm1
	
	# F[k,j] at (k * nl + j)
	mov %rax, %r10
	imul %rcx, %r10
	add %r9, %r10
	movsd (%r12,%r10,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rax
	jmp .loop_g_k
	
.store_g:
	# G[i,j] at (i * nl + j)
	mov %r8, %r10
	imul %rcx, %r10
	add %r9, %r10
	movsd %xmm0, (%r15,%r10,8)
	
	inc %r9
	jmp .loop_g_j
	
.next_g_i:
	inc %r8
	jmp .loop_g_i
	
.done_g:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	add $8, %rsp
	pop %rbp
	ret
