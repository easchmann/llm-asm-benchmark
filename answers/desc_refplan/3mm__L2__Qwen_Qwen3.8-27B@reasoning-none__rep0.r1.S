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
	movq  56(%rsp), %r10   # A
	movq  64(%rsp), %r11   # B
	movq  72(%rsp), %r12   # F
	movq  80(%rsp), %r13   # C
	movq  88(%rsp), %r14   # D
	movq  96(%rsp), %r15   # G

	# Save sizes in callee-saved regs
	movq %rdi, %rbx    # rbx = ni
	movq %rsi, %r10    # r10 = nj
	movq %rdx, %r11    # r11 = nk
	movq %rcx, %r12    # r12 = nl
	movq %r8,  %r13    # r13 = nm
	# r14 = D pointer (already), r15 = G pointer (already)
	# r9 = E pointer
	# A = r14? No, A was loaded into r10 but r10 is now nj. Let me reassign.
	# Actually, let me just keep the pointers in memory or re-load.
	# Let me re-read the stack since I pushed 6 regs.
	# A=56, B=64, F=72, C=80, D=88, G=96
	# I'll just use them directly with loads when needed, or store in unused regs.
	# Let's use: r14 for A, r11 for B, r12 for F, r13 for C, r14 for D, r15 for G
	# But r14 and r15 are callee saved, I already used them for D and G.
	# Let me just re-load them each time or store in memory.
	# Actually, let's just use the stack directly for the pointers.

	# ============ Product 1: E = A * B ============
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# A is ni x nk, B is nk x nj, E is ni x nj
	# Row i of A: A + i*nk
	# Row k of B: B + k*nj
	# Row i of E: E + i*nj

	# i from 0 to ni-1
	movq %rbx, %rcx   # rcx = i
	jmp .Lp1_i_start
.Lp1_i_body:
	movq %rcx, %rdi
	imulq %r11, %rdi  # rdi = i * nk (for A row)
	movq 56(%rsp), %rax
	leaq (,%rdi,8), %rax   # rax = A[i]
	movq %rcx, %rsi
	imulq %r10, %rsi  # rsi = i * nj (for E row)
	leaq (,%rsi,8), %rsi   # rsi = E[i]

	# Zero E[i]
	movq %r10, %rdx   # rdx = nj
	movq %rsi, %r8    # r8 = current ptr for E[i]
	vxorpd %xmm0, %xmm0, %ymm0
	movq %rdx, %rcx
	shr $2, %rcx
	jmp .Lp1_zvec_start
.Lp1_zvec_body:
	vmovupd %ymm0, 0(%r8)
	addq $32, %r8
	decq %rcx
	jnz .Lp1_zvec_body
.Lp1_zvec_start:
	movq %r10, %rcx
	andq $3, %rcx
	jmp .Lp1_zscl_start
.Lp1_zscl_body:
	vmovq %xmm0, 0(%r8)
	addq $8, %r8
	decq %rcx
	jnz .Lp1_zscl_body
.Lp1_zscl_start:

	# k from 0 to nk-1
	movq %r11, %rdx   # rdx = k
	jmp .Lp1_k_start
.Lp1_k_body:
	# Load A[i][k]
	movq %rcx, %rax
	imulq %r11, %rax
	addq %rdx, %rax
	leaq (,%rax,8), %rax
	addq 56(%rsp), %rax  # rax = &A[i][k]
	vbroadcastsd 0(%rax), %ymm0

	# For each j in 0..nj-1: E[i][j] += A[i][k] * B[k][j]
	movq %rdx, %rax
	imulq %r10, %rax  # rax = k * nj
	addq 64(%rsp), %rax  # rax = B[k]
	movq %r10, %rsi   # rsi = j
	jmp .Lp1_jvec_start
.Lp1_jvec_body:
	vmovupd 0(%rax), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd 0(%r15), %ymm1, %ymm1
	vmovupd %ymm1, 0(%r15)
	addq $32, %rax
	addq $32, %r15
	decq %rsi
	jmp .Lp1_jvec_start
.Lp1_jvec_start:
	cmpq $4, %rsi
	jb .Lp1_jscl
	subq $4, %rsi
	jmp .Lp1_jvec_body
.Lp1_jscl:
	# Scalar tail
	vextractf128 $0, %ymm0, %xmm2
	movq %r10, %rsi
	andq $3, %rsi
	jmp .Lp1_jscl_start
.Lp1_jscl_body:
	vmovsd 0(%rax), %xmm1
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd 0(%r15), %xmm1, %xmm1
	vmovsd %xmm1, 0(%r15)
	addq $8, %rax
	addq $8, %r15
	decq %rsi
	jnz .Lp1_jscl_body
.Lp1_jscl_start:

	decq %rdx
	jge .Lp1_k_body
.Lp1_k_start:

	decq %rcx
	jge .Lp1_i_body
.Lp1_i_start:

	# ============ Product 2: F = C * D ============
	# F[i][j] = sum_k C[i][k] * D[k][j]
	# C is nj x nm, D is nm x nl, F is nj x nl
	# Row i of C: C + i*nm
	# Row k of D: D + k*nl
	# Row i of F: F + i*nl

	movq %r10, %rcx   # rcx = i (0 to nj-1)
	jmp .Lp2_i_start
.Lp2_i_body:
	movq %rcx, %rdi
	imulq %r13, %rdi  # rdi = i * nm
	leaq (,%rdi,8), %rdi
	addq 80(%rsp), %rdi  # rdi = C[i]
	movq %rcx, %rsi
	imulq %r12, %rsi  # rsi = i * nl
	leaq (,%rsi,8), %rsi
	addq 72(%rsp), %rsi  # rsi = F[i]

	# Zero F[i]
	movq %r12, %rdx
	movq %rsi, %r8
	vxorpd %xmm0, %xmm0, %ymm0
	movq %rdx, %rcx
	shr $2, %rcx
	jmp .Lp2_zvec_start
.Lp2_zvec_body:
	vmovupd %ymm0, 0(%r8)
	addq $32, %r8
	decq %rcx
	jnz .Lp2_zvec_body
.Lp2_zvec_start:
	movq %r12, %rcx
	andq $3, %rcx
	jmp .Lp2_zscl_start
.Lp2_zscl_body:
	vmovq %xmm0, 0(%r8)
	addq $8, %r8
	decq %rcx
	jnz .Lp2_zscl_body
.Lp2_zscl_start:

	# k from 0 to nm-1
	movq %r13, %rdx
	jmp .Lp2_k_start
.Lp2_k_body:
	movq %rcx, %rax
	imulq %r13, %rax
	addq %rdx, %rax
	leaq (,%rax,8), %rax
	addq 80(%rsp), %rax  # rax = &C[i][k]
	vbroadcastsd 0(%rax), %ymm0

	movq %rdx, %rax
	imulq %r12, %rax
	addq 88(%rsp), %rax  # rax = D[k]
	movq %r12, %rsi
	movq %r12, %r15  # r15 = F[i] + j*8... no, r15 should be pointer to F[i] + j
	# Let me recompute: r15 = F[i] + j*8
	# At start of j loop, r15 = F[i]
	movq %rsi, %r15  # This is wrong, rsi is nl, not the pointer
	# Let me fix: r15 = F[i] pointer
	movq %rcx, %rax
	imulq %r12, %rax
	leaq (,%rax,8), %rax
	addq 72(%rsp), %rax  # rax = F[i]
	movq %rax, %r15     # r15 = F[i]
	jmp .Lp2_jvec_start
.Lp2_jvec_body:
	vmovupd 0(%r14), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd 0(%r15), %ymm1, %ymm1
	vmovupd %ymm1, 0(%r15)
	addq $32, %r14
	addq $32, %r15
	decq %rsi
	jmp .Lp2_jvec_start
.Lp2_jvec_start:
	cmpq $4, %rsi
	jb .Lp2_jscl
	subq $4, %rsi
	jmp .Lp2_jvec_body
.Lp2_jscl:
	vextractf128 $0, %ymm0, %xmm2
	movq %r12, %rsi
	andq $3, %rsi
	jmp .Lp2_jscl_start
.Lp2_jscl_body:
	vmovsd 0(%r14), %xmm1
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd 0(%r15), %xmm1, %xmm1
	vmovsd %xmm1, 0(%r15)
	addq $8, %r14
	addq $8, %r15
	decq %rsi
	jnz .Lp2_jscl_body
.Lp2_jscl_start:

	decq %rdx
	jge .Lp2_k_body
.Lp2_k_start:

	decq %rcx
	jge .Lp2_i_body
.Lp2_i_start:

	# ============ Product 3: G = E * F ============
	# G[i][j] = sum_k E[i][k] * F[k][j]
	# E is ni x nj, F is nj x nl, G is ni x nl
	# Row i of E: E + i*nj
	# Row k of F: F + k*nl
	# Row i of G: G + i*nl

	movq %rbx, %rcx   # rcx = i (0 to ni-1)
	jmp .Lp3_i_start
.Lp3_i_body:
	movq %rcx, %rdi
	imulq %r10, %rdi  # rdi = i * nj
	leaq (,%rdi,8), %rdi
	addq 56(%rsp), %rdi  # rdi = E[i]  -- Wait, E is at r9, not 56(%rsp)
	# E is the 7th arg, which was in r9. Let me check: A=56, B=64, F=72, C=80, D=88, G=96
	# E was in r9 on entry. I didn't save it. Let me re-read from stack? No, E is not on stack.
	# I need to save E. Let me reload from r9 if I still have it. But I may have clobbered r9.
	# Actually, I didn't clobber r9 in the code above. Let me check... I used r9 nowhere. So r9 still has E.
	movq %r9, %rax
	leaq (,%rdi,8), %rax  # rax = E[i]
	movq %rcx, %rsi
	imulq %r12, %rsi  # rsi = i * nl
	leaq (,%rsi,8), %rsi
	addq 96(%rsp), %rsi  # rsi = G[i]

	# Zero G[i]
	movq %r12, %rdx
	movq %rsi, %r8
	vxorpd %xmm0, %xmm0, %ymm0
	movq %rdx, %rcx
	shr $2, %rcx
	jmp .Lp3_zvec_start
.Lp3_zvec_body:
	vmovupd %ymm0, 0(%r8)
	addq $32, %r8
	decq %rcx
	jnz .Lp3_zvec_body
.Lp3_zvec_start:
	movq %r12, %rcx
	andq $3, %rcx
	jmp .Lp3_zscl_start
.Lp3_zscl_body:
	vmovq %xmm0, 0(%r8)
	addq $8, %r8
	decq %rcx
	jnz .Lp3_zscl_body
.Lp3_zscl_start:

	# k from 0 to nj-1
	movq %r10, %rdx
	jmp .Lp3_k_start
.Lp3_k_body:
	movq %rcx, %rax
	imulq %r10, %rax
	addq %rdx, %rax
	leaq (,%rax,8), %rax
	addq %r9, %rax  # rax = &E[i][k]
	vbroadcastsd 0(%rax), %ymm0

	movq %rdx, %rax
	imulq %r12, %rax
	leaq (,%rax,8), %rax
	addq 72(%rsp), %rax  # rax = F[k]
	movq %rax, %r14     # r14 = F[k]
	movq %rcx, %rax
	imulq %r12, %rax
	leaq (,%rax,8), %rax
	addq 96(%rsp), %rax  # rax = G[i]
	movq %rax, %r15     # r15 = G[i]
	movq %r12, %rsi     # rsi = j counter
	jmp .Lp3_jvec_start
.Lp3_jvec_body:
	vmovupd 0(%r14), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd 0(%r15), %ymm1, %ymm1
	vmovupd %ymm1, 0(%r15)
	addq $32, %r14
	addq $32, %r15
	decq %rsi
	jmp .Lp3_jvec_start
.Lp3_jvec_start:
	cmpq $4, %rsi
	jb .Lp3_jscl
	subq $4, %rsi
	jmp .Lp3_jvec_body
.Lp3_jscl:
	vextractf128 $0, %ymm0, %xmm2
	movq %r12, %rsi
	andq $3, %rsi
	jmp .Lp3_jscl_start
.Lp3_jscl_body:
	vmovsd 0(%r14), %xmm1
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd 0(%r15), %xmm1, %xmm1
	vmovsd %xmm1, 0(%r15)
	addq $8, %r14
	addq $8, %r15
	decq %rsi
	jnz .Lp3_jscl_body
.Lp3_jscl_start:

	decq %rdx
	jge .Lp3_k_body
.Lp3_k_start:

	decq %rcx
	jge .Lp3_i_body
.Lp3_i_start:

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm3, .-mm3
