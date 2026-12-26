	.text
	.globl mm3
	.type mm3, @function

mm3:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	# Arguments are at rbp+8, rbp+16, ..., rbp+72
	# rbp+0 = saved rbp
	# rbp+8 = saved rbx
	# rbp+16 = saved r12
	# rbp+24 = saved r13
	# rbp+32 = saved r14
	# rbp+40 = saved r15
	# rbp+48 = saved r10
	# rbp+56 = saved r11
	# rbp+64 = original rsp
	# rbp+72 = ni (arg 1)
	# rbp+80 = nj (arg 2)
	# rbp+88 = nk (arg 3)
	# rbp+96 = nl (arg 4)
	# rbp+104 = nm (arg 5)
	# rbp+112 = E (arg 6)
	# rbp+120 = A (arg 7)
	# rbp+128 = B (arg 8)
	# rbp+136 = F (arg 9)
	# rbp+144 = C (arg 10)
	# rbp+152 = D (arg 11)
	# rbp+160 = G (arg 12)

	movq %rdi, %r12		# r12 = ni
	movq %rsi, %r13		# r13 = nj
	movq %rdx, %r14		# r14 = nk
	movq %rcx, %r15		# r15 = nl
	movq %r8,  %rbx		# rbx = nm
	movq %r9,  %r10		# r10 = E

	movq 120(%rbp), %r11	# r11 = A
	movq 128(%rbp), %r9		# r9  = B
	movq 136(%rbp), %r8		# r8  = F
	movq 144(%rbp), %rdi	# rdi = C
	movq 152(%rbp), %rsi	# rsi = D
	movq 160(%rbp), %rdx	# rdx = G

	# MATMUL 1: E(r10) = A(r11) * B(r9)
	# A: r12 x r14, B: r14 x r13, E: r12 x r13
	movq $0, %rax		# i=0
.Lmm1_i:
	cmpq %r12, %rax
	jge .Lmm1_end
	movq $0, %rcx		# j=0
.Lmm1_j:
	cmpq %r13, %rcx
	jge .Lmm1_i_next
	movq $0, %rdx		# k=0
	# Load zero into xmm0
	pxor %xmm0, %xmm0
.Lmm1_k:
	cmpq %r14, %rdx
	jge .Lmm1_k_end
	# A[i*nk+k]: A_ptr + (i*nk+k)*8
	movq %rax, %rsi		# rsi=i
	movq %r14, %rdi		# rdi=nk
	imulq %rsi, %rdi		# rdi=i*nk
	addq %rdx, %rdi		# rdi=i*nk+k
	movsd (%r11, %rdi, 8), %xmm1
	# B[k*nj+j]: B_ptr + (k*nj+j)*8
	movq %rdx, %rsi		# rsi=k
	movq %r13, %rdi		# rdi=nj
	imulq %rsi, %rdi		# rdi=k*nj
	addq %rcx, %rdi		# rdi=k*nj+j
	movsd (%r9, %rdi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm1_k
.Lmm1_k_end:
	# E[i*nj+j] = sum
	movq %rax, %rsi		# rsi=i
	movq %r13, %rdi		# rdi=nj
	imulq %rsi, %rdi		# rdi=i*nj
	addq %rcx, %rdi		# rdi=i*nj+j
	movsd %xmm0, (%r10, %rdi, 8)
	incq %rcx
	jmp .Lmm1_j
.Lmm1_i_next:
	incq %rax
	jmp .Lmm1_i
.Lmm1_end:

	# MATMUL 2: F(r8) = C(rdi) * D(rsi)
	# C: r13 x rbx, D: rbx x r15, F: r13 x r15
	movq $0, %rax		# i=0 (over nj=r13)
.Lmm2_i:
	cmpq %r13, %rax
	jge .Lmm2_end
	movq $0, %rcx		# j=0 (over nl=r15)
.Lmm2_j:
	cmpq %r15, %rcx
	jge .Lmm2_i_next
	movq $0, %rdx		# k=0 (over nm=rbx)
	pxor %xmm0, %xmm0
.Lmm2_k:
	cmpq %rbx, %rdx
	jge .Lmm2_k_end
	# C[i*nm+k]: C_ptr + (i*nm+k)*8
	movq %rax, %rsi		# rsi=i
	movq %rbx, %rdi		# rdi=nm
	imulq %rsi, %rdi		# rdi=i*nm
	addq %rdx, %rdi		# rdi=i*nm+k
	movsd (%rdi, %rdi, 8), %xmm1
	# D[k*nl+j]: D_ptr + (k*nl+j)*8
	movq %rdx, %rsi		# rsi=k
	movq %r15, %rdi		# rdi=nl
	imulq %rsi, %rdi		# rdi=k*nl
	addq %rcx, %rdi		# rdi=k*nl+j
	movsd (%rsi, %rdi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm2_k
.Lmm2_k_end:
	# F[i*nl+j] = sum
	movq %rax, %rsi		# rsi=i
	movq %r15, %rdi		# rdi=nl
	imulq %rsi, %rdi		# rdi=i*nl
	addq %rcx, %rdi		# rdi=i*nl+j
	movsd %xmm0, (%r8, %rdi, 8)
	incq %rcx
	jmp .Lmm2_j
.Lmm2_i_next:
	incq %rax
	jmp .Lmm2_i
.Lmm2_end:

	# Now compute G = E * F
	# E: r12 x r13, F: r13 x r15, G: r12 x r15
	movq $0, %rax		# i=0 (over ni=r12)
.Lmm3_i:
	cmpq %r12, %rax
	jge .Lmm3_end
	movq $0, %rcx		# j=0 (over nl=r15)
.Lmm3_j:
	cmpq %r15, %rcx
	jge .Lmm3_i_next
	movq $0, %rdx		# k=0 (over nj=r13)
	pxor %xmm0, %xmm0
.Lmm3_k:
	cmpq %r13, %rdx
	jge .Lmm3_k_end
	# E[i*nj+k]: E_ptr + (i*nj+k)*8
	movq %rax, %rsi		# rsi=i
	movq %r13, %rdi		# rdi=nj
	imulq %rsi, %rdi		# rdi=i*nj
	addq %rdx, %rdi		# rdi=i*nj+k
	movsd (%r10, %rdi, 8), %xmm1
	# F[k*nl+j]: F_ptr + (k*nl+j)*8
	movq %rdx, %rsi		# rsi=k
	movq %r15, %rdi		# rdi=nl
	imulq %rsi, %rdi		# rdi=k*nl
	addq %rcx, %rdi		# rdi=k*nl+j
	movsd (%r8, %rdi, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %rdx
	jmp .Lmm3_k
.Lmm3_k_end:
	# G[i*nl+j] = sum
	movq %rax, %rsi		# rsi=i
	movq %r15, %rdi		# rdi=nl
	imulq %rsi, %rdi		# rdi=i*nl
	addq %rcx, %rdi		# rdi=i*nl+j
	movsd %xmm0, (%rdx, %rdi, 8)
	incq %rcx
	jmp .Lmm3_j
.Lmm3_i_next:
	incq %rax
	jmp .Lmm3_i
.Lmm3_end:

	# Restore callee-saved registers
	movq %rbp, %rsp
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
