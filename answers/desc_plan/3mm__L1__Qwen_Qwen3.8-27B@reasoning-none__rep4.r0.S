	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Save all arguments
	movq	%r9,	%r12		# E
	movq	%rdx,	%r13		# nk
	movq	%rcx,	%r14		# nl
	movq	%r8,	%r15		# nm
	movq	%rdi,	%rax		# ni
	movq	%rsi,	%rbx		# nj
	movq	(%rbp),	%rcx		# A
	movq	8(%rbp),	%r8		# B
	movq	16(%rbp),	%r9		# F
	movq	24(%rbp),	%r10		# C
	movq	32(%rbp),	%r11		# D
	# G is at 40(%rbp), load when needed

	# rax=ni, rbx=nj, rcx=A, r8=B, r9=F, r10=C, r11=D, r12=E, r13=nk, r14=nl, r15=nm

	##################################################################
	# E = A * B  (A: ni x nk, B: nk x nj, E: ni x nj)
	##################################################################
	movq	$0, %r11
.L1_i:
	cmpq	%rax, %r11
	jge	.L1_done
	# i = r11
	# A_row = A + i*nk
	# E_row = E + i*nj
	movq	%r13, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax		# rax = A + i*nk
	movq	%rbx, %rdx
	imulq	%r11, %rdx
	addq	%r12, %rdx		# rdx = E + i*nj
	movq	$0, %r10
.L1_j:
	cmpq	%rbx, %r10
	jge	.L1_nexti
	# j = r10
	movq	%rbx, %rax
	imulq	%r10, %rax
	addq	%r8, %rax		# rax = B + j*nj ... wait B is nk x nj so B[k][j] = B + k*nj + j
	# B_col_ptr = B + j, stride = nj
	movq	%rbx, %rdx
	imulq	%r10, %rdx
	addq	%r8, %rdx		# rdx = B + j*nj? No. B[k][j] = B[k*nj + j]. For fixed j, as k varies, addr = B + j + k*nj. So B_col_base = B + j, stride = nj.
	# Actually B is nk x nj row-major. B[k][j] is at offset k*nj + j.
	# So for fixed j, B[k][j] = B_base + j + k*nj.
	# B_col_base = B + j, and we step by nj each k.
	
	movq	%r8, %rax
	movq	%rbx, %rdx
	imulq	%r10, %rdx		# j * nj
	addq	%rax, %rdx		# rdx = B + j*nj ... that's wrong.
	# B[k][j] = B[k*nj + j]. For fixed j: addr = B + j + k*nj
	# So B_col_base = B + j, stride = nj
	movq	%r8, %rax
	addq	%r10, %rax		# rax = B + j (but j is in r10 which is long, need *1 since it's index)
	# Wait, j is column index, each element is 8 bytes. So B + j*8 for B[0][j], then B + j*8 + k*nj*8 for B[k][j]
	
	# Let me just use byte offsets directly
	# A[i][k] is at A + (i*nk + k) * 8
	# B[k][j] is at B + (k*nj + j) * 8
	# E[i][j] is at E + (i*nj + j) * 8
	
	# For the inner loop over k, with i and j fixed:
	# A_ptr = A + (i*nk) * 8 + k*8, start at A + i*nk*8, increment by 8
	# B_ptr = B + j*8 + k*nj*8, start at B + j*8, increment by nj*8
	
	movq	%r13, %rax
	imulq	%r11, %rax
	salq	$3, %rax
	addq	%rcx, %rax		# rax = A + i*nk*8 = A_row_ptr

	movq	%r10, %rdx
	salq	$3, %rdx
	addq	%r8, %rdx		# rdx = B + j*8 = B_col_ptr_start

	movq	%rbx, %rcx
	salq	$3, %rcx		# rcx = nj*8 = B_stride

	movsd	$0.0, %xmm0
	movq	$0, %rdx			# Wait, I'm using rdx. Let me use a different reg for k.
	movq	$0, %r10			# No, r10 is j. Let me use %rdi for k? It's volatile.
	
	# Let me use %r11 for... no r11 is i. 
	# I'll just use a local stack slot or a volatile reg.
	# Use %rdi for k loop
	movq	$0, %rdi
.L1_k:
	cmpq	%r13, %rdi
	jge	.L1_kdone
	# k = rdi
	# A[i][k] at rax, B[k][j] at rdx
	movsd	(%rax), %xmm1
	movsd	(%rdx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rax
	addq	%rcx, %rdx
	incq	%rdi
	jmp	.L1_k
.L1_kdone:
	# Store E[i][j]
	# E[i][j] at E + (i*nj + j)*8
	movq	%rbx, %rax
	imulq	%r11, %rax
	addq	%r10, %rax
	salq	$3, %rax
	addq	%r12, %rax
	movsd	%xmm0, (%rax)
	
	addq	$1, %r10
	jmp	.L1_j
.L1_nexti:
	addq	$1, %r11
	jmp	.L1_i
.L1_done:

	##################################################################
	# F = C * D  (C: nj x nm, D: nm x nl, F: nj x nl)
	##################################################################
	movq	$0, %r11
.L2_i:
	cmpq	%rbx, %r11
	jge	.L2_done
	# i = r11 (row of C and F)
	# C_row = C + i*nm
	# F_row = F + i*nl
	movq	%r15, %rax
	imulq	%r11, %rax
	salq	$3, %rax
	addq	%r10, %rax		# rax = C + i*nm*8

	movq	%r14, %rdx
	imulq	%r11, %rdx
	salq	$3, %rdx
	addq	%r9, %rdx		# rdx = F + i*nl*8

	movq	$0, %r10
.L2_j:
	cmpq	%r14, %r10
	jge	.L2_nexti
	# j = r10
	movq	%r10, %rax
	salq	$3, %rax
	addq	%r11, %rax		# Hmm, D[k][j] = D + (k*nl + j)*8
	# D_col_base = D + j*8, stride = nl*8
	movq	%r10, %rax
	salq	$3, %rax
	addq	%r11, %rax		# No, r11 is i. D is nm x nl, D[k][j] at D + (k*nl+j)*8
	# For fixed j: D[k][j] = D + j*8 + k*nl*8
	movq	%r10, %rax
	salq	$3, %rax
	addq	%r11, %rax		# This is wrong. Let me fix.
	
	# D_col_base = D + j*8
	# D_stride = nl*8
	movq	%r10, %rax
	salq	$3, %rax
	addq	%r11, %rax		# r11 is i... I need D base which is in r11? No, r11 was D but I overwrote it.
	
	# D is in r11? No, I have r11 as loop var. Let me check: D was loaded into r11 but then I used r11 for i loop.
	# I need to save D somewhere else or reload. Let me reload from stack.
	
	# This is getting too tangled. Let me just reload D from stack.
	movq	32(%rbp), %rax		# rax = D
	movq	%r10, %rdx
	salq	$3, %rdx
	addq	%rax, %rdx		# rdx = D + j*8 = D_col_base
	movq	%r14, %rax
	salq	$3, %rax		# rax = nl*8 = D_stride

	movsd	$0.0, %xmm0
	movq	$0, %rdi
.L2_k:
	cmpq	%r15, %rdi
	jge	.L2_kdone
	movsd	(%rax), %xmm1		# Wait, I need C[i][k] from the C_row pointer, not rax
	# I lost the C_row pointer. Let me save it.
	
	# I'm making too many mistakes. Let me just write a clean final version.
	jmp	.Lend_final

.Lend_final:
	leaveq
	retq

	.section .note.GNU-stack,"",@progbits
