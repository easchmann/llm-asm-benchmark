	.text
	.globl	mm3
	.type	mm3, @function

# Computes:
#   E = A(ni x nk) * B(nk x nj)
#   F = C(nj x nm) * D(nm x nl)
#   G = E(ni x nj) * F(nj x nl)
#
# Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack args (at entry): 8=A, 16=B, 24=F, 32=C, 40=D, 48=G
#
# Frame layout (offsets from rsp after prologue):
#   0=ni 8=nj 16=nk 24=nl 32=nm 40=E 48=A 56=B 64=F 72=C 80=D 88=G
#
# MATMUL R, CC, K, X, Y, OUT  (frame offsets of each parameter)
#   for i < R, j < CC:
#     OUT[i*CC + j] = sum_{k<K} X[i*K + k] * Y[k*CC + j]
#
# Register use inside MATMUL:
#   r10 = i, r11 = j, rcx = k count, rbx = X row base,
#   r12 = OUT row base, r13 = Y column base, r14 = X ptr,
#   r15 = Y ptr, rbp = CC*8 (Y row stride), xmm0 = accumulator

	.macro MATMUL NR, NC, NK, PX, PY, PO
	movq	$0, %r10
1:
	cmpq	\NR(%rsp), %r10
	jge	9f

	# rbx = X + i*K*8
	movq	\NK(%rsp), %rax
	shlq	$3, %rax
	movq	%r10, %rbx
	imulq	%rax, %rbx
	addq	\PX(%rsp), %rbx

	# r12 = OUT + i*CC*8
	movq	\NC(%rsp), %rax
	shlq	$3, %rax
	movq	%r10, %r12
	imulq	%rax, %r12
	addq	\PO(%rsp), %r12

	movq	$0, %r11
2:
	cmpq	\NC(%rsp), %r11
	jge	3f

	# r13 = Y + j*8
	movq	%r11, %r13
	shlq	$3, %r13
	addq	\PY(%rsp), %r13

	xorpd	%xmm0, %xmm0
	movq	\NK(%rsp), %rcx
	movq	%rbx, %r14
	movq	%r13, %r15
	movq	\NC(%rsp), %rbp
	shlq	$3, %rbp
4:
	movsd	(%r14), %xmm1
	mulsd	(%r15), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %r14
	addq	%rbp, %r15
	decq	%rcx
	jnz	4b

	movsd	%xmm0, (%r12,%r11,8)
	incq	%r11
	jmp	2b
3:
	incq	%r10
	jmp	1b
9:
	.endm

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	# Save register arguments into the frame
	movq	%rdi, 0(%rsp)		# ni
	movq	%rsi, 8(%rsp)		# nj
	movq	%rdx, 16(%rsp)		# nk
	movq	%rcx, 24(%rsp)		# nl
	movq	%r8, 32(%rsp)		# nm
	movq	%r9, 40(%rsp)		# E

	# Copy stack arguments into the frame
	# entry rsp + 8 = A; current rsp = entry rsp - 144, so A is at rsp+152
	movq	152(%rsp), %rax
	movq	%rax, 48(%rsp)		# A
	movq	160(%rsp), %rax
	movq	%rax, 56(%rsp)		# B
	movq	168(%rsp), %rax
	movq	%rax, 64(%rsp)		# F
	movq	176(%rsp), %rax
	movq	%rax, 72(%rsp)		# C
	movq	184(%rsp), %rax
	movq	%rax, 80(%rsp)		# D
	movq	192(%rsp), %rax
	movq	%rax, 88(%rsp)		# G

	# E[ni x nj] = A[ni x nk] * B[nk x nj]
	MATMUL	0, 8, 16, 48, 56, 40

	# F[nj x nl] = C[nj x nm] * D[nm x nl]
	MATMUL	8, 24, 32, 72, 80, 64

	# G[ni x nl] = E[ni x nj] * F[nj x nl]
	MATMUL	0, 24, 8, 40, 64, 88

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
