.globl mm3

.text
mm3:
	# Arguments (System V AMD64 ABI):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# [rsp+8] = A, [rsp+16] = B, [rsp+24] = F, [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
	
	push %rbp
	mov %rsp, %rbp
	
	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Load pointer arguments from stack
	mov 16(%rbp), %r10      # A
	mov 24(%rbp), %r11      # B
	mov 32(%rbp), %r12      # F
	mov 40(%rbp), %r13      # C
	mov 48(%rbp), %r14      # D
	mov 56(%rbp), %r15      # G
	
	mov %r9, %rbx           # rbx = E
	
	# First compute E = A * B (ni x nk) * (nk x nj) -> (ni x nj)
	xor %r8d, %r8d          # i = 0 (use r8d to clear upper bits)
.loop_e_i:
	cmp %edi, %r8d
	jge .done_e
	
	xor %r9d, %r9d          # j = 0
.loop_e_j:
	cmp %esi, %r9d
	jge .next_e_i
	
	# E[i,j] = sum over k of A[i,k] * B[k,j]
	pxor %xmm0, %xmm0       # sum = 0.0
	xor %eax, %eax          # k = 0
	
.loop_e_k:
	cmp %edx, %eax
	jge .store_e
	
	# A[i,k] at (i * nk + k)
	mov %r8d, %ecx
	imul %edx, %ecx
	add %eax, %ecx
	movsd (%r10,%rcx,8), %xmm1
	
	# B[k,j] at (k * nj + j)
	mov %eax, %ecx
	imul %esi, %ecx
	add %r9d, %ecx
	movsd (%r11,%rcx,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %eax
	jmp .loop_e_k
	
.store_e:
	# E[i,j] at (i * nj + j)
	mov %r8d, %ecx
	imul %esi, %ecx
	add %r9d, %ecx
	movsd %xmm0, (%rbx,%rcx,8)
	
	inc %r9d
	jmp .loop_e_j
	
.next_e_i:
	inc %r8d
	jmp .loop_e_i
	
.done_e:
	# Now compute F = C * D (nj x nm) * (nm x nl) -> (nj x nl)
	xor %r8d, %r8d          # i = 0
.loop_f_i:
	cmp %esi, %r8d
	jge .done_f
	
	xor %r9d, %r9d          # j = 0
.loop_f_j:
	cmp %ecx, %r9d
	jge .next_f_i
	
	# F[i,j] = sum over k of C[i,k] * D[k,j]
	pxor %xmm0, %xmm0       # sum = 0.0
	xor %eax, %eax          # k = 0
	
.loop_f_k:
	cmp %r8d, %r8d          # Compare k (in eax) with nm (in r8d)
	mov 48(%rbp), %r10d     # Get nm value
	cmp %r10d, %eax
	jge .store_f
	
	# C[i,k] at (i * nm + k)
	mov %r8d, %r11d
	imul %r10d, %r11d
	add %eax, %r11d
	movsd (%r13,%r11,8), %xmm1
	
	# D[k,j] at (k * nl + j)
	mov %eax, %r11d
	imul %ecx, %r11d
	add %r9d, %r11d
	movsd (%r14,%r11,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %eax
	jmp .loop_f_k
	
.store_f:
	# F[i,j] at (i * nl + j)
	mov %r8d, %r11d
	imul %ecx, %r11d
	add %r9d, %r11d
	movsd %xmm0, (%r12,%r11,8)
	
	inc %r9d
	jmp .loop_f_j
	
.next_f_i:
	inc %r8d
	jmp .loop_f_i
	
.done_f:
	# Finally compute G = E * F (ni x nj) * (nj x nl) -> (ni x nl)
	xor %r8d, %r8d          # i = 0
.loop_g_i:
	cmp %edi, %r8d
	jge .done_g
	
	xor %r9d, %r9d          # j = 0
.loop_g_j:
	cmp %ecx, %r9d
	jge .next_g_i
	
	# G[i,j] = sum over k of E[i,k] * F[k,j]
	pxor %xmm0, %xmm0       # sum = 0.0
	xor %eax, %eax          # k = 0
	
.loop_g_k:
	cmp %esi, %eax
	jge .store_g
	
	# E[i,k] at (i * nj + k)
	mov %r8d, %r10d
	imul %esi, %r10d
	add %eax, %r10d
	movsd (%rbx,%r10,8), %xmm1
	
	# F[k,j] at (k * nl + j)
	mov %eax, %r10d
	imul %ecx, %r10d
	add %r9d, %r10d
	movsd (%r12,%r10,8), %xmm2
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %eax
	jmp .loop_g_k
	
.store_g:
	# G[i,j] at (i * nl + j)
	mov %r8d, %r10d
	imul %ecx, %r10d
	add %r9d, %r10d
	movsd %xmm0, (%r15,%r10,8)
	
	inc %r9d
	jmp .loop_g_j
	
.next_g_i:
	inc %r8d
	jmp .loop_g_i
	
.done_g:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
