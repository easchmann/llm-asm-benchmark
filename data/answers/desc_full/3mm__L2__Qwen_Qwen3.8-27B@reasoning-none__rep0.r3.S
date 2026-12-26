	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %r9
	movq %rsp, %rbp

	# Arguments (System V ABI):
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# Stack: [16] A, [24] B, [32] F, [40] C, [48] D, [56] G
	movq %rdi, %r12		# r12 = ni
	movq %rsi, %r13		# r13 = nj
	movq %rdx, %r14		# r14 = nk
	movq %rcx, %r15		# r15 = nl
	movq %r8,  %rbx		# rbx = nm
	movq %r9,  %r10		# r10 = E
	movq 16(%rbp), %r11	# r11 = A
	movq 24(%rbp), %r9		# r9  = B
	movq 32(%rbp), %r8		# r8  = F
	movq 40(%rbp), %rdi	# rdi = C
	movq 48(%rbp), %rsi	# rsi = D
	movq 56(%rbp), %rdx	# rdx = G

	# E = A * B
	# A: ni x nk, B: nk x nj, E: ni x nj
	movq $0, %rax		# i
.Lmm1_i:
	cmpq %r12, %rax
	jge .Lmm1_end
	movq $0, %rcx		# j
.Lmm1_j:
	cmpq %r13, %rcx
	jge .Lmm1_i_next
	pxor %xmm0, %xmm0
	movq $0, %rdx		# k
.Lmm1_k:
	cmpq %r14, %rdx
	jge .Lmm1_k_end
	# A[i*nk + k]
	leaq (%r11, %rax, 8), %rsi
	shlq $3, %rsi
	# Actually: A_ptr + (i*nk + k)*8
	# Let me compute properly:
	# offset = (i*nk + k) * 8
	# Use: base + index*8 where index = i*nk + k
	movq %r14, %rsi
	imulq %rax, %rsi		# rsi = i*nk
	addq %rdx, %rsi		# rsi = i*nk + k
	movsd (%r11, %rsi, 8), %xmm1
	# B[k*nj + j]
	movq %r13, %rsi
	imulq %rdx, %rsi		# rsi = k*nj
	addq %rcx, %rsi		# rsi = k*nj + j
	movsd (%r9, %rsi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm1_k
.Lmm1_k_end:
	# E[i*nj + j]
	movq %r13, %rsi
	imulq %rax, %rsi		# rsi = i*nj
	addq %rcx, %rsi		# rsi = i*nj + j
	movsd %xmm0, (%r10, %rsi, 8)
	incq %rcx
	jmp .Lmm1_j
.Lmm1_i_next:
	incq %rax
	jmp .Lmm1_i
.Lmm1_end:

	# F = C * D
	# C: nj x nm, D: nm x nl, F: nj x nl
	movq $0, %rax		# i (over nj)
.Lmm2_i:
	cmpq %r13, %rax
	jge .Lmm2_end
	movq $0, %rcx		# j (over nl)
.Lmm2_j:
	cmpq %r15, %rcx
	jge .Lmm2_i_next
	pxor %xmm0, %xmm0
	movq $0, %rdx		# k (over nm)
.Lmm2_k:
	cmpq %rbx, %rdx
	jge .Lmm2_k_end
	# C[i*nm + k]
	movq %rbx, %rsi
	imulq %rax, %rsi		# rsi = i*nm
	addq %rdx, %rsi		# rsi = i*nm + k
	movsd (%rdi, %rsi, 8), %xmm1
	# D[k*nl + j]
	movq %r15, %rsi
	imulq %rdx, %rsi		# rsi = k*nl
	addq %rcx, %rsi		# rsi = k*nl + j
	movsd (%rsi, %rsi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm2_k
.Lmm2_k_end:
	# F[i*nl + j]
	movq %r15, %rsi
	imulq %rax, %rsi		# rsi = i*nl
	addq %rcx, %rsi		# rsi = i*nl + j
	movsd %xmm0, (%r8, %rsi, 8)
	incq %rcx
	jmp .Lmm2_j
.Lmm2_i_next:
	incq %rax
	jmp .Lmm2_i
.Lmm2_end:

	# G = E * F
	# E: ni x nj, F: nj x nl, G: ni x nl
	movq $0, %rax		# i (over ni)
.Lmm3_i:
	cmpq %r12, %rax
	jge .Lmm3_end
	movq $0, %rcx		# j (over nl)
.Lmm3_j:
	cmpq %r15, %rcx
	jge .Lmm3_i_next
	pxor %xmm0, %xmm0
	movq $0, %rdx		# k (over nj)
.Lmm3_k:
	cmpq %r13, %rdx
	jge .Lmm3_k_end
	# E[i*nj + k]
	movq %r13, %rsi
	imulq %rax, %rsi		# rsi = i*nj
	addq %rdx, %rsi		# rsi = i*nj + k
	movsd (%r10, %rsi, 8), %xmm1
	# F[k*nl + j]
	movq %r15, %rsi
	imulq %rdx, %rsi		# rsi = k*nl
	addq %rcx, %rsi		# rsi = k*nl + j
	movsd (%r8, %rsi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm3_k
.Lmm3_k_end:
	# G[i*nl + j]
	movq %r15, %rsi
	imulq %rax, %rsi		# rsi = i*nl
	addq %rcx, %rsi		# rsi = i*nl + j
	movsd %xmm0, (%rdx, %rsi, 8)
	incq %rcx
	jmp .Lmm3_j
.Lmm3_i_next:
	incq %rax
	jmp .Lmm3_i
.Lmm3_end:

	movq %rbp, %rsp
	popq %r9
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
