	.text
	.globl mm3
	.type mm3, @function
	.section .note.GNU-stack, "", @progbits

mm3:
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load arguments from stack
	# After 6 pushes, stack is 48 bytes above entry rsp
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# A is at 8(%rsp) on entry, but after 6 pushes it's at 8+48=56(%rsp)
	movq 56(%rsp), %r12   # A_base
	movq 64(%rsp), %r11   # B_base
	movq 72(%rsp), %r10   # F_base
	movq 80(%rsp), %r14   # C_base
	movq 88(%rsp), %r13   # D_base
	movq 96(%rsp), %r15   # G_base

	# GEMM 1: E = A * B
	# A is ni x nk, B is nk x nj, E is ni x nj
	# p=ni, r=nk, q=nj
	# Y_base=A (r12), Z_base=B (r11), X_base=E (r9)
	movq %r12, %rbx       # Y_base = A
	movq %r11, %r13       # Z_base = B
	movq %r9, %r14        # X_base = E
	movq %rdi, %rax       # rows = ni
	movq %rdx, %rcx       # inner = nk
	movq %rsi, %r11       # cols = nj (reuse r11 since B_base is loaded)

	movq $0, %r8          # row index i
.L1_row:
	cmpq %rax, %r8
	jge .L1_end

	# r15 points to row i of X (E)
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# rbp points to row i of Y (A)
	imulq %rcx, %r8, %rdx
	leaq (%rbx, %rdx, 8), %rbp

	# Zero out row i of X (E)
	movq %r11, %rax       # cols
	shrq $2, %rax
	testq %rax, %rax
	jz .L1_zscl
	vorpsd %ymm0, %ymm0
.L1_zvl:
	vmovups %ymm0, (%r15)
	addq $32, %r15
	decq %rax
	jnz .L1_zvl
.L1_zscl:
	movq %r11, %rax
	andq $3, %rax
	jz .L1_kstart
.L1_zsl:
	movl $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .L1_zsl
.L1_kstart:
	# Re-point r15 to start of row i of X
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# k loop
	movq $0, %rdx         # k index
.L1_k:
	cmpq %rcx, %rdx       # compare with nk
	jge .L1_nrow

	# rbp points to A[i][k]
	# Broadcast A[i][k] to ymm0
	vbroadcastsd (%rbp), %ymm0
	addq $8, %rbp

	# r13 points to B[k][0]
	imulq %r11, %rdx, %rax
	leaq (%r13, %rax, 8), %r10   # temp: row k of B in r10

	# Vector part: process 4 doubles at a time
	movq %r11, %rax
	shrq $2, %rax
	testq %rax, %rax
	jz .L1_jscl
.L1_jvl:
	vmovups (%r10), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%r15), %ymm1, %ymm1
	vmovups %ymm1, (%r15)
	addq $32, %r10
	addq $32, %r15
	decq %rax
	jnz .L1_jvl
.L1_jscl:
	# Scalar tail
	movq %r11, %rax
	andq $3, %rax
	testq %rax, %rax
	jz .L1_knext
.L1_jsl:
	vmovsd (%r10), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd (%r15), %xmm1, %xmm1
	vmovsd %xmm1, (%r15)
	addq $8, %r10
	addq $8, %r15
	decq %rax
	jnz .L1_jsl
.L1_knext:
	# Re-point r15 to start of current row (we advanced it during vector/scalar)
	# Actually, we need to recompute because we modified r15
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15
	incq %rdx
	jmp .L1_k

.L1_nrow:
	incq %r8
	jmp .L1_row
.L1_end:

	# GEMM 2: F = C * D
	# C is nj x nm, D is nm x nl, F is nj x nl
	# p=nj, r=nm, q=nl
	# Y_base=C (r14), Z_base=D (r13), X_base=F (r10)
	movq %r14, %rbx       # Y_base = C
	movq %r13, %r13       # Z_base = D (already)
	movq %r10, %r14       # X_base = F
	movq %rsi, %rax       # rows = nj
	movq %r8, %rcx        # inner = nm
	movq %rcx, %rax       # wait, rcx=nl from entry? No.
	# Let me reload: rcx=nl, r8=nm
	# p=nj (rsi), r=nm (r8), q=nl (rcx)
	movq %rsi, %rax       # rows = nj
	movq %r8, %rcx        # inner = nm
	movq %rcx, %r11       # cols = nl (but we need to save rcx first)
	# Actually: r8=nm, rcx=nl
	# Let me use: rows=rax=nj, inner=r8=nm, cols=rcx=nl
	# Re-set r11 to cols
	movq %rcx, %r11       # cols = nl

	movq $0, %r8          # row index i
.L2_row:
	cmpq %rax, %r8
	jge .L2_end

	# r15 points to row i of X (F)
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# rbp points to row i of Y (C)
	imulq %rcx, %r8, %rdx
	leaq (%rbx, %rdx, 8), %rbp

	# Zero out row i of X (F)
	movq %r11, %rax       # cols
	shrq $2, %rax
	testq %rax, %rax
	jz .L2_zscl
	vorpsd %ymm0, %ymm0
.L2_zvl:
	vmovups %ymm0, (%r15)
	addq $32, %r15
	decq %rax
	jnz .L2_zvl
.L2_zscl:
	movq %r11, %rax
	andq $3, %rax
	jz .L2_kstart
.L2_zsl:
	movl $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .L2_zsl
.L2_kstart:
	# Re-point r15 to start of row i of X
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# k loop
	movq $0, %rdx         # k index
.L2_k:
	cmpq %rcx, %rdx       # compare with nm
	jge .L2_nrow

	# rbp points to C[i][k]
	vbroadcastsd (%rbp), %ymm0
	addq $8, %rbp

	# r13 points to D[k][0]
	imulq %r11, %rdx, %rax
	leaq (%r13, %rax, 8), %r10   # row k of D

	# Vector part
	movq %r11, %rax
	shrq $2, %rax
	testq %rax, %rax
	jz .L2_jscl
.L2_jvl:
	vmovups (%r10), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%r15), %ymm1, %ymm1
	vmovups %ymm1, (%r15)
	addq $32, %r10
	addq $32, %r15
	decq %rax
	jnz .L2_jvl
.L2_jscl:
	movq %r11, %rax
	andq $3, %rax
	testq %rax, %rax
	jz .L2_knext
.L2_jsl:
	vmovsd (%r10), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd (%r15), %xmm1, %xmm1
	vmovsd %xmm1, (%r15)
	addq $8, %r10
	addq $8, %r15
	decq %rax
	jnz .L2_jsl
.L2_knext:
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15
	incq %rdx
	jmp .L2_k

.L2_nrow:
	incq %r8
	jmp .L2_row
.L2_end:

	# GEMM 3: G = E * F
	# E is ni x nj, F is nj x nl, G is ni x nl
	# p=ni, r=nj, q=nl
	# Y_base=E (r9), Z_base=F (r10), X_base=G (r15)
	movq %r9, %rbx        # Y_base = E
	movq %r10, %r13       # Z_base = F
	movq %r15, %r14       # X_base = G
	movq %rdi, %rax       # rows = ni
	movq %rsi, %rcx       # inner = nj
	movq %rcx, %r11       # cols = nl

	movq $0, %r8          # row index i
.L3_row:
	cmpq %rax, %r8
	jge .L3_end

	# r15 points to row i of X (G)
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# rbp points to row i of Y (E)
	imulq %rcx, %r8, %rdx
	leaq (%rbx, %rdx, 8), %rbp

	# Zero out row i of X (G)
	movq %r11, %rax       # cols
	shrq $2, %rax
	testq %rax, %rax
	jz .L3_zscl
	vorpsd %ymm0, %ymm0
.L3_zvl:
	vmovups %ymm0, (%r15)
	addq $32, %r15
	decq %rax
	jnz .L3_zvl
.L3_zscl:
	movq %r11, %rax
	andq $3, %rax
	jz .L3_kstart
.L3_zsl:
	movl $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .L3_zsl
.L3_kstart:
	# Re-point r15 to start of row i of X
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15

	# k loop
	movq $0, %rdx         # k index
.L3_k:
	cmpq %rcx, %rdx       # compare with nj
	jge .L3_nrow

	# rbp points to E[i][k]
	vbroadcastsd (%rbp), %ymm0
	addq $8, %rbp

	# r13 points to F[k][0]
	imulq %r11, %rdx, %rax
	leaq (%r13, %rax, 8), %r10   # row k of F

	# Vector part
	movq %r11, %rax
	shrq $2, %rax
	testq %rax, %rax
	jz .L3_jscl
.L3_jvl:
	vmovups (%r10), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd (%r15), %ymm1, %ymm1
	vmovups %ymm1, (%r15)
	addq $32, %r10
	addq $32, %r15
	decq %rax
	jnz .L3_jvl
.L3_jscl:
	movq %r11, %rax
	andq $3, %rax
	testq %rax, %rax
	jz .L3_knext
.L3_jsl:
	vmovsd (%r10), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vaddsd (%r15), %xmm1, %xmm1
	vmovsd %xmm1, (%r15)
	addq $8, %r10
	addq $8, %r15
	decq %rax
	jnz .L3_jsl
.L3_knext:
	imulq %r11, %r8, %rdx
	leaq (%r14, %rdx, 8), %r15
	incq %rdx
	jmp .L3_k

.L3_nrow:
	incq %r8
	jmp .L3_row
.L3_end:

	vzeroupper

	# Pop registers in reverse order
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size mm3, .-mm3
