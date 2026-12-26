.globl mm3
.text
mm3:
	# Arguments (System V x86-64 calling convention):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $24, %rsp
	
	# Save arguments in callee-saved registers
	mov %rdi, %r12	# ni
	mov %rsi, %r13	# nj
	mov %rdx, %r14	# nk
	mov %rcx, %r15	# nl
	mov %r8, %rbx	# nm
	mov %r9, %r10	# E
	
	# Load remaining arguments from stack (adjust for pushed registers)
	mov 56(%rbp), %r11	# A
	mov 64(%rbp), %r8	# B
	mov 72(%rbp), %r9	# F
	mov 80(%rbp), %rax	# C
	mov 88(%rbp), %rcx	# D
	mov 96(%rbp), %rsi	# G
	
	# Store pointers on stack
	mov %rax, -24(%rbp)	# C
	mov %rcx, -16(%rbp)	# D
	mov %rsi, -8(%rbp)	# G
	
	# Phase 1: Compute E = A * B (ni x nj)
	# E is at r10, A is at r11, B is at r8
	# ni = r12, nj = r13, nk = r14
	
	xor %rsi, %rsi		# i = 0
.loop_e_i:
	cmp %r12, %rsi
	jge .done_e
	
	xor %rdi, %rdi		# j = 0
.loop_e_j:
	cmp %r13, %rdi
	jge .done_e_row
	
	# Compute E[i*nj + j] = sum of A[i*nk + k] * B[k*nj + j]
	xorpd %xmm0, %xmm0	# sum = 0.0
	xor %rcx, %rcx		# k = 0
	
.loop_e_k:
	cmp %r14, %rcx
	jge .done_e_sum
	
	# Load A[i*nk + k]
	mov %rsi, %rax
	imul %r14, %rax
	add %rcx, %rax
	movsd (%r11, %rax, 8), %xmm1
	
	# Load B[k*nj + j]
	mov %rcx, %rax
	imul %r13, %rax
	add %rdi, %rax
	movsd (%r8, %rax, 8), %xmm2
	
	# Multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rcx
	jmp .loop_e_k
	
.done_e_sum:
	# Store E[i*nj + j]
	mov %rsi, %rax
	imul %r13, %rax
	add %rdi, %rax
	movsd %xmm0, (%r10, %rax, 8)
	
	inc %rdi
	jmp .loop_e_j
	
.done_e_row:
	inc %rsi
	jmp .loop_e_i
	
.done_e:
	# Phase 2: Compute F = C * D (nj x nl)
	# F is at r9, C is at -24(%rbp), D is at -16(%rbp)
	# nj = r13, nm = rbx, nl = r15
	
	mov -24(%rbp), %r11	# C
	mov -16(%rbp), %r8	# D
	
	xor %rsi, %rsi		# i = 0
.loop_f_i:
	cmp %r13, %rsi
	jge .done_f
	
	xor %rdi, %rdi		# j = 0
.loop_f_j:
	cmp %r15, %rdi
	jge .done_f_row
	
	# Compute F[i*nl + j] = sum of C[i*nm + k] * D[k*nl + j]
	xorpd %xmm0, %xmm0	# sum = 0.0
	xor %rcx, %rcx		# k = 0
	
.loop_f_k:
	cmp %rbx, %rcx
	jge .done_f_sum
	
	# Load C[i*nm + k]
	mov %rsi, %rax
	imul %rbx, %rax
	add %rcx, %rax
	movsd (%r11, %rax, 8), %xmm1
	
	# Load D[k*nl + j]
	mov %rcx, %rax
	imul %r15, %rax
	add %rdi, %rax
	movsd (%r8, %rax, 8), %xmm2
	
	# Multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rcx
	jmp .loop_f_k
	
.done_f_sum:
	# Store F[i*nl + j]
	mov %rsi, %rax
	imul %r15, %rax
	add %rdi, %rax
	movsd %xmm0, (%r9, %rax, 8)
	
	inc %rdi
	jmp .loop_f_j
	
.done_f_row:
	inc %rsi
	jmp .loop_f_i
	
.done_f:
	# Phase 3: Compute G = E * F (ni x nl)
	# G is at -8(%rbp), E is at r10, F is at r9
	# ni = r12, nj = r13, nl = r15
	
	mov -8(%rbp), %r11	# G
	
	xor %rsi, %rsi		# i = 0
.loop_g_i:
	cmp %r12, %rsi
	jge .done_g
	
	xor %rdi, %rdi		# j = 0
.loop_g_j:
	cmp %r15, %rdi
	jge .done_g_row
	
	# Compute G[i*nl + j] = sum of E[i*nj + k] * F[k*nl + j]
	xorpd %xmm0, %xmm0	# sum = 0.0
	xor %rcx, %rcx		# k = 0
	
.loop_g_k:
	cmp %r13, %rcx
	jge .done_g_sum
	
	# Load E[i*nj + k]
	mov %rsi, %rax
	imul %r13, %rax
	add %rcx, %rax
	movsd (%r10, %rax, 8), %xmm1
	
	# Load F[k*nl + j]
	mov %rcx, %rax
	imul %r15, %rax
	add %rdi, %rax
	movsd (%r9, %rax, 8), %xmm2
	
	# Multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %rcx
	jmp .loop_g_k
	
.done_g_sum:
	# Store G[i*nl + j]
	mov %rsi, %rax
	imul %r15, %rax
	add %rdi, %rax
	movsd %xmm0, (%r11, %rax, 8)
	
	inc %rdi
	jmp .loop_g_j
	
.done_g_row:
	inc %rsi
	jmp .loop_g_i
	
.done_g:
	# Cleanup
	add $24, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
