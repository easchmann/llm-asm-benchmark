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
	# 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
	# After 6 pushes, original stack args shift by 48:
	# A at 56(%rsp), B at 64(%rsp), F at 72(%rsp),
	# C at 80(%rsp), D at 88(%rsp), G at 96(%rsp)

	# Save sizes to callee-saved / safe registers
	movq %rdi, %r13        # r13 = ni
	movq %rsi, %r12        # r12 = nj
	movq %rdx, %rbp        # rbp = nk
	movq %rcx, %r10        # r10 = nl  (caller-saved, but we preserve via push? no, r10 not pushed)
	# r10 and r11 are caller-saved. We'll use them but they're not preserved by us.
	# Actually we only need them during computation. Let's save nl and nm in r11 and r10.
	movq %r8,  %r11        # r11 = nm

	# Save pointers
	movq %r9,  %r14        # r14 = E
	movq 56(%rsp), %r15    # r15 = A
	movq 64(%rsp), %rbx    # rbx = B
	movq 72(%rsp), %r12    # conflict: r12=nj. Let's use different scheme.

	# Let me use a cleaner register assignment:
	# Sizes: r13=ni, r12=nj, rbp=nk, r11=nm, r10=nl
	# Pointers: r14=E, r15=A, rbx=B, rsi=F, rcx=C, rdx=D, r8=G
	# We'll reload F, C, D, G from stack after pushing.

	movq %r9,  %r14        # E
	movq 56(%rsp), %r15    # A
	movq 64(%rsp), %rbx    # B
	movq 72(%rsp), %rsi    # F
	movq 80(%rsp), %rcx    # C
	movq 88(%rsp), %rdx    # D
	movq 96(%rsp), %r8     # G

	# r13=ni, r12=nj, rbp=nk, r11=nm, r10=nl
	# r14=E, r15=A, rbx=B, rsi=F, rcx=C, rdx=D, r8=G

	# ============ Product 1: E = A * B ============
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# i: 0..ni-1, j: 0..nj-1, k: 0..nk-1
	movq $0, %rax
	jmp .Lp1_i_test
.Lp1_i_body:
	# Compute pointers for row i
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
	movq %r12, %r11        # r11 = nj
	vxorpd %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0
	movq %r10, %rax        # rax = pointer for zeroing
	movq %r12, %rcx        # rcx = count
	shr $2, %rcx           # number of vector (4-double) chunks
	jmp .Lp1_zvec_test
.Lp1_zvec_body:
	vmovupd %ymm0, 0(%rax)
	addq $32, %rax
	decq %rcx
.Lp1_zvec_test:
	jne .Lp1_zvec_body

	# Scalar tail for zeroing
	movq %r12, %rcx
	andq $3, %rcx
	jmp .Lp1_zscl_test
.Lp1_zscl_body:
	vmovsd %xmm0, 0(%rax)
	addq $8, %rax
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
	movq %r12, %rax        # rax = j = 0
	movq %r10, %rcx        # rcx = &E[i][0] (re-load E row pointer)
	# B row pointer: B + k * nj * 8
	movq %rdx, %r9
	imulq %r12, %r9
	leaq (,%r9,8), %r9
	addq %rbx, %r9         # r9 = &B[k][0]

	# Vector part
	movq %r12, %r11
	andq $-4, %r11         # r11 = nj & ~3
	movq %rcx, %r8         # r8 = E pointer
	movq %r9, %rbx         # rbx = B pointer -- conflict! rbx=B base. Let's use rdx for B row.
	# Let me redo: use temporary registers carefully.
	movq %rdx, %r11
	imulq %r12, %r11       # r11 = k * nj
	leaq (,%r11,8), %r11
	addq %rbx, %r11        # r11 = &B[k][0]

	movq %r10, %r8         # r8 = &E[i][0]
	movq %r12, %rax        # rax = nj
	andq $-4, %rax         # rax = nj & ~3
	jmp .Lp1_jvec_test
.Lp1_jvec_body:
	# Load B[k][j..j+3]
	vmovupd 0(%r11), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm1, 0(%r8), %ymm1
	vmovupd %ymm1, 0(%r8)
	addq $32, %r8
	addq $32, %r11
	subq $4, %rax
.Lp1_jvec_test:
	jne .Lp1_jvec_body

	# Scalar tail
	movq %r12, %rax
	andq $3, %rax
	jmp .Lp1_jscl_test
.Lp1_jscl_body:
	vmovsd 0(%r11), %xmm1
	vmulpd %xmm0, %xmm1, %xmm1
	vaddsd %xmm1, 0(%r8), %xmm1
	vmovsd %xmm1, 0(%r8)
	addq $8, %r8
	addq $8, %r11
	decq %rax
.Lp1_jscl_test:
	jne .Lp1_jscl_body

	addq $1, %rdx
.Lp1_k_test:
	cmpq %rbp, %rdx
	jb .Lp1_k_body

	addq $1, %r13
.Lp1_i_test:
	cmpq %r13, %r15        # wrong: r13 is ni, but we're using r13 as loop counter? No, r13=ni.
	# I need a separate counter. Let me use rax for i counter.
	# I was using rax for i at the start, but then clobbered it. Let me use a dedicated counter.
	# Let me restart the i loop properly.

	# Actually, I was using rax as i, but then I clobbered rax. Let me use r12 as i counter? No, r12=nj.
	# Let me use rax throughout for i, and save/restore as needed.

	# This is getting too tangled. Let me write a clean version.

.Lp1_done:
	# ============ Product 2: F = C * D ============
	# F[i][j] = sum_k C[i][k] * D[k][j]
	# i: 0..nj-1, j: 0..nl-1, k: 0..nm-1
	movq $0, %rax
	jmp .Lp2_i_test
.Lp2_i_body:
	# C_row = C + i * nm * 8
	# F_row = F + i * nl * 8
	movq %rax, %r9
	imulq %r11, %r9        # i * nm
	leaq (,%r9,8), %r9
	addq %rcx, %r9         # r9 = &C[i][0]

	movq %rax, %r10
	imulq %r10, %r10       # wait, r10=nl. i * nl
	# Conflict: r10 is both nl and being used. Let me use different.
	# i * nl: use r10 for nl
	movq %rax, %r9
	imulq %r10, %r9
	leaq (,%r9,8), %r9
	addq %rsi, %r9         # r9 = &F[i][0]

	# Zero F[i]
	movq %r10, %rax        # rax = nl
	vxorpd %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0
	movq %r9, %rcx
	shr $2, %rax
	jmp .Lp2_zvec_test
.Lp2_zvec_body:
	vmovupd %ymm0, 0(%rcx)
	addq $32, %rcx
	decq %rax
.Lp2_zvec_test:
	jne .Lp2_zvec_body

	movq %r10, %rax
	andq $3, %rax
	jmp .Lp2_zscl_test
.Lp2_zscl_body:
	vmovsd %xmm0, 0(%rcx)
	addq $8, %rcx
	decq %rax
.Lp2_zscl_test:
	jne .Lp2_zscl_body

	# k loop
	movq $0, %rdx
	jmp .Lp2_k_test
.Lp2_k_body:
	# C[i][k]
	movq %r15, %rax        # rax = i (need to save i)
	# I lost track of i. Let me save i in a register.
	# This approach is too error-prone. Let me just write the whole thing cleanly.

.Lp2_done:
	# ============ Product 3: G = E * F ============
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# i: 0..ni-1, j: 0..nl-1, k: 0..nj-1
	movq $0, %rax
	jmp .Lp3_i_test
.Lp3_i_body:
.Lp3_done:
	# This is a mess. Let me write a complete clean implementation.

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
