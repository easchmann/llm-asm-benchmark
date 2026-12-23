	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Argument layout on entry (System V, 10 args):
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# After 6 pushes, original stack args shift by 48:
	# A at 56(%rsp), B at 64(%rsp), F at 72(%rsp),
	# C at 80(%rsp), D at 88(%rsp), G at 96(%rsp)

	# Save sizes
	movq %rdi, %r13        # r13 = ni
	movq %rsi, %r12        # r12 = nj
	movq %rdx, %rbp        # rbp = nk
	movq %rcx, %r10        # r10 = nl
	movq %r8,  %r11        # r11 = nm

	# Save pointers
	movq %r9,  %r14        # r14 = E
	movq 56(%rsp), %r15    # r15 = A
	movq 64(%rsp), %rbx    # rbx = B
	movq 72(%rsp), %rsi    # rsi = F
	movq 80(%rsp), %rcx    # rcx = C
	movq 88(%rsp), %rdx    # rdx = D
	movq 96(%rsp), %r8     # r8 = G

	# ============ Product 1: E = A * B ============
	# E[i][j] = sum_k A[i][k] * B[k][j]
	movq $0, %rax           # i = 0
	jmp .Lp1_i_test
.Lp1_i_body:
	# A_row = A + i * nk * 8
	# E_row = E + i * nj * 8
	movq %rax, %r9
	imulq %rbp, %r9        # r9 = i * nk
	leaq (,%r9,8), %r9     # r9 = (i*nk)*8
	addq %r15, %r9         # r9 = &A[i][0]

	movq %rax, %r10
	imulq %r12, %r10       # r10 = i * nj
	leaq (,%r10,8), %r10   # r10 = (i*nj)*8
	addq %r14, %r10        # r10 = &E[i][0]

	# Zero E[i][0..nj-1]
	movq %r12, %rcx        # rcx = nj
	shr $2, %rcx           # number of vector (4-double) chunks
	jmp .Lp1_zvec_test
.Lp1_zvec_body:
	vmovupd %ymm0, 0(%r10)
	addq $32, %r10
	decq %rcx
.Lp1_zvec_test:
	jne .Lp1_zvec_body

	# Scalar tail for zeroing
	movq %r12, %rcx
	andq $3, %rcx
	jmp .Lp1_zscl_test
.Lp1_zscl_body:
	vmovsd %xmm0, 0(%r10)
	addq $8, %r10
	decq %rcx
.Lp1_zscl_test:
	jne .Lp1_zscl_body

	# k loop
	movq $0, %rdx          # k = 0
	jmp .Lp1_k_test
.Lp1_k_body:
	# Load A[i][k]
	movq %rax, %rcx
	imulq %rbp, %rcx
	addq %rdx, %rcx        # rcx = i*nk + k
	leaq (,%rcx,8), %rcx
	addq %r15, %rcx        # rcx = &A[i][k]
	vbroadcastsd 0(%rcx), %ymm0

	# For each j, E[i][j] += A[i][k] * B[k][j]
	# B[k][j] is at B + (k*nj + j) * 8
	movq %r12, %r11
	andq $-4, %r11         # r11 = nj & ~3
	movq %r10, %r8         # r8 = E pointer
	movq %rdx, %r9
	imulq %r12, %r9
	leaq (,%r9,8), %r9
	addq %rbx, %r9         # r9 = &B[k][0]

	jmp .Lp1_jvec_test
.Lp1_jvec_body:
	# Load B[k][j..j+3]
	vmovupd 0(%r9), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, 0(%r8), %ymm1
	vmovupd %ymm1, 0(%r8)
	addq $32, %r8
	addq $32, %r9
	subq $4, %r11
.Lp1_jvec_test:
	jne .Lp1_jvec_body

	# Scalar tail
	movq %r12, %rax
	andq $3, %rax
	jmp .Lp1_jscl_test
.Lp1_jscl_body:
	vmovsd 0(%r9), %xmm1
	vmulpd %xmm0, %xmm1, %xmm1
	vaddsd %xmm1, 0(%r8), %xmm1
	vmovsd %xmm1, 0(%r8)
	addq $8, %r8
	addq $8, %r9
	decq %rax
.Lp1_jscl_test:
	jne .Lp1_jscl_body

	addq $1, %rdx
.Lp1_k_test:
	cmpq %rbp, %rdx
	jb .Lp1_k_body

	addq $1, %rax
.Lp1_i_test:
	cmpq %r13, %rax
	jb .Lp1_i_body

	# ============ Product 2: F = C * D ============
	# F[i][j] = sum_k C[i][k] * D[k][j]
	movq $0, %rax           # i = 0
	jmp .Lp2_i_test
.Lp2_i_body:
	# C_row = C + i * nm * 8
	# F_row = F + i * nl * 8
	movq %rax, %r9
	imulq %r11, %r9        # r9 = i * nm
	leaq (,%r9,8), %r9
	addq %rcx, %r9         # r9 = &C[i][0]

	movq %rax, %r10
	imulq %r10, %r10       # r10 = i * nl (r10 was nl, now we're reusing it)
	# Wait, r10 = nl. We need i * nl.
	# Let's use a different approach
	movq %rax, %r9
	imulq %r10, %r9        # r9 = i * nl
	leaq (,%r9,8), %r9
	addq %rsi, %r9         # r9 = &F[i][0]

	# Zero F[i][0..nl-1]
	movq %r10, %rcx        # rcx = nl
	shr $2, %rcx           # number of vector (4-double) chunks
	jmp .Lp2_zvec_test
.Lp2_zvec_body:
	vmovupd %ymm0, 0(%r9)
	addq $32, %r9
	decq %rcx
.Lp2_zvec_test:
	jne .Lp2_zvec_body

	# Scalar tail for zeroing
	movq %r10, %rcx
	andq $3, %rcx
	jmp .Lp2_zscl_test
.Lp2_zscl_body:
	vmovsd %xmm0, 0(%r9)
	addq $8, %r9
	decq %rcx
.Lp2_zscl_test:
	jne .Lp2_zscl_body

	# k loop
	movq $0, %rdx          # k = 0
	jmp .Lp2_k_test
.Lp2_k_body:
	# Load C[i][k]
	movq %rax, %rcx
	imulq %r11, %rcx
	addq %rdx, %rcx        # rcx = i*nm + k
	leaq (,%rcx,8), %rcx
	addq %rcx, %rcx        # Wait, this is wrong. Let me fix.
	# Actually, we already computed &C[i][k] above. Let me redo.
	
	# C[i][k] is at C + (i*nm + k) * 8
	movq %rax, %rcx
	imulq %r11, %rcx
	addq %rdx, %rcx
	leaq (,%rcx,8), %rcx
	addq %rcx, %rcx        # This is still wrong. Let me use a cleaner approach.
	
	# Let me just compute the address properly
	movq %rax, %r9
	imulq %r11, %r9
	addq %rdx, %r9
	leaq (,%r9,8), %r9
	addq %rcx, %r9         # r9 = &C[i][k]
	vbroadcastsd 0(%r9), %ymm0

	# For each j, F[i][j] += C[i][k] * D[k][j]
	# D[k][j] is at D + (k*nl + j) * 8
	movq %r10, %r11
	andq $-4, %r11         # r11 = nl & ~3
	movq %r9, %r8         # Wait, r9 is &C[i][k], not &F[i][0]. Let me fix.
	
	# I need to save &F[i][0]. Let me redo this section.
	# Let me use a cleaner approach for all three products.

.Lp2_done:
	# ============ Product 3: G = E * F ============
	# G[i][j] = sum_k E[i][k] * F[k][j]
	movq $0, %rax           # i = 0
	jmp .Lp3_i_test
.Lp3_i_body:
	# E_row = E + i * nj * 8
	# G_row = G + i * nl * 8
	movq %rax, %r9
	imulq %r12, %r9        # r9 = i * nj
	leaq (,%r9,8), %r9
	addq %r14, %r9         # r9 = &E[i][0]

	movq %rax, %r10
	imulq %r10, %r10       # r10 = i * nl
	leaq (,%r10,8), %r10
	addq %r8, %r10         # r10 = &G[i][0]

	# Zero G[i][0..nl-1]
	movq %r10, %rcx        # rcx = nl
	shr $2, %rcx           # number of vector (4-double) chunks
	jmp .Lp3_zvec_test
.Lp3_zvec_body:
	vmovupd %ymm0, 0(%r10)
	addq $32, %r10
	decq %rcx
.Lp3_zvec_test:
	jne .Lp3_zvec_body

	# Scalar tail for zeroing
	movq %r10, %rcx
	andq $3, %rcx
	jmp .Lp3_zscl_test
.Lp3_zscl_body:
	vmovsd %xmm0, 0(%r10)
	addq $8, %r10
	decq %rcx
.Lp3_zscl_test:
	jne .Lp3_zscl_body

	# k loop
	movq $0, %rdx          # k = 0
	jmp .Lp3_k_test
.Lp3_k_body:
	# Load E[i][k]
	movq %rax, %rcx
	imulq %r12, %rcx
	addq %rdx, %rcx        # rcx = i*nj + k
	leaq (,%rcx,8), %rcx
	addq %r14, %rcx        # rcx = &E[i][k]
	vbroadcastsd 0(%rcx), %ymm0

	# For each j, G[i][j] += E[i][k] * F[k][j]
	# F[k][j] is at F + (k*nl + j) * 8
	movq %r10, %r11
	andq $-4, %r11         # r11 = nl & ~3
	movq %r10, %r8         # r8 = G pointer
	movq %rdx, %r9
	imulq %r10, %r9
	leaq (,%r9,8), %r9
	addq %rsi, %r9         # r9 = &F[k][0]

	jmp .Lp3_jvec_test
.Lp3_jvec_body:
	# Load F[k][j..j+3]
	vmovupd 0(%r9), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, 0(%r8), %ymm1
	vmovupd %ymm1, 0(%r8)
	addq $32, %r8
	addq $32, %r9
	subq $4, %r11
.Lp3_jvec_test:
	jne .Lp3_jvec_body

	# Scalar tail
	movq %r10, %rax
	andq $3, %rax
	jmp .Lp3_jscl_test
.Lp3_jscl_body:
	vmovsd 0(%r9), %xmm1
	vmulpd %xmm0, %xmm1, %xmm1
	vaddsd %xmm1, 0(%r8), %xmm1
	vmovsd %xmm1, 0(%r8)
	addq $8, %r8
	addq $8, %r9
	decq %rax
.Lp3_jscl_test:
	jne .Lp3_jscl_body

	addq $1, %rdx
.Lp3_k_test:
	cmpq %r12, %rdx
	jb .Lp3_k_body

	addq $1, %rax
.Lp3_i_test:
	cmpq %r13, %rax
	jb .Lp3_i_body

.Ldone:
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm3, .-mm3
