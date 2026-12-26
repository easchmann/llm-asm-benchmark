# mm3: E = A*B, F = C*D, G = E*F  (row-major, double precision)
#
# Signature:
#   void mm3(long ni, long nj, long nk, long nl, long nm,
#            double *E, const double *A, const double *B, double *F,
#            const double *C, const double *D, double *G)
#
# Registers: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args at entry: 8=A 16=B 24=F 32=C 40=D 48=G

	.text
	.globl mm3
	.type mm3, @function

# MATMUL XO, YO, RO, MO, KO, NO
#   Computes R (MxN) = X (MxK) * Y (KxN).
#   XO, YO, RO, MO, KO, NO are offsets from %rsp of the
#   pointer/size slots. Summation over k is sequential, so each
#   element is accumulated in the same order as a naive i-j-k loop.
	.macro MATMUL XO, YO, RO, MO, KO, NO
	movq \MO(%rsp), %rbx        # rbx = i remaining (M)
	movq \KO(%rsp), %r12        # r12 = K
	movq \NO(%rsp), %rbp        # rbp = N
	movq \XO(%rsp), %r14        # r14 = X row pointer
	movq \RO(%rsp), %r15        # r15 = R row pointer
	movq \YO(%rsp), %r13        # r13 = Y base pointer
	leaq (,%rbp,8), %r10        # r10 = N*8 (bytes per row of Y and R)
	leaq (,%r12,8), %r11        # r11 = K*8 (bytes per row of X)
	testq %rbx, %rbx
	jle end\@

iloop\@:
	# Zero the current row of R.
	movq %r15, %r9
	movq %rbp, %rcx
zl\@:
	testq %rcx, %rcx
	jz zd\@
	movq $0, (%r9)
	addq $8, %r9
	decq %rcx
	jmp zl\@
zd\@:
	# rsi = pointer to X[i][k], rdi = pointer to Y[k][0], rdx = k remaining
	movq %r14, %rsi
	movq %r13, %rdi
	movq %r12, %rdx

kl\@:
	testq %rdx, %rdx
	jz kd\@
	vbroadcastsd (%rsi), %ymm0      # ymm0 = a = X[i][k] (low lane holds a)
	movq %rdi, %r8                  # r8 = Y[k][j] pointer
	movq %r15, %r9                  # r9 = R[i][j] pointer
	movq %rbp, %rcx                 # rcx = j remaining

jv\@:                               # vector loop, 4 doubles at a time
	cmpq $4, %rcx
	jb jt\@
	vmovupd (%r8), %ymm1
	vmulpd %ymm0, %ymm1, %ymm1
	vmovupd (%r9), %ymm2
	vaddpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r9)
	addq $32, %r8
	addq $32, %r9
	subq $4, %rcx
	jmp jv\@

jt\@:                               # scalar tail
	testq %rcx, %rcx
	jz jd\@
	vmovsd (%r8), %xmm1
	vmulsd %xmm0, %xmm1, %xmm1
	vmovsd (%r9), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, (%r9)
	addq $8, %r8
	addq $8, %r9
	decq %rcx
	jmp jt\@

jd\@:
	addq %r10, %rdi                 # next row of Y
	addq $8, %rsi                   # next element of X row
	decq %rdx
	jmp kl\@

kd\@:
	addq %r10, %r15                 # next row of R
	addq %r11, %r14                 # next row of X
	decq %rbx
	jnz iloop\@

end\@:
	.endm

mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $96, %rsp

	# Local copies of scalar sizes and E.
	movq %rdi, 0(%rsp)      # ni
	movq %rsi, 8(%rsp)      # nj
	movq %rdx, 16(%rsp)     # nk
	movq %rcx, 24(%rsp)     # nl
	movq %r8, 32(%rsp)      # nm
	movq %r9, 40(%rsp)      # E

	# Stack arguments (relative to current %rsp):
	#   A=152  B=160  F=168  C=176  D=184  G=192

	# E (ni x nj) = A (ni x nk) * B (nk x nj)
	MATMUL 152, 160, 40, 0, 16, 8

	# F (nj x nl) = C (nj x nm) * D (nm x nl)
	MATMUL 176, 184, 168, 8, 32, 24

	# G (ni x nl) = E (ni x nj) * F (nj x nl)
	MATMUL 40, 168, 192, 0, 8, 24

	vzeroupper
	addq $96, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
