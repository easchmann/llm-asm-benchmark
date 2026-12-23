# mm3: three chained matrix multiplications
#   E = A*B  (ni x nk) * (nk x nj)
#   F = C*D  (nj x nm) * (nm x nl)
#   G = E*F  (ni x nj) * (nj x nl)
# System V AMD64. Args:
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack: 16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G

	.text

# Generic phase: out(MxN) = left(MxK) * right(KxN), all row-major.
# Register use inside (matches plan):
#   rdi=M, rcx=K, r9=N*8, r8=K*8, rbx=(N*8)&-32,
#   r12=i, r13=left row ptr, r14=out row ptr, r15=right base,
#   r11=col byte offset, r10=k, rax=walking left ptr, rdx=walking right ptr,
#   ymm0=acc, ymm1=right vec, ymm2=broadcast; xmm0/xmm1 scalar
	.macro	MMPHASE mslot, kslot, nslot, leftop, rightop, outop
	mov	\mslot, %rdi		# M
	mov	\kslot, %rcx		# K
	mov	\nslot, %r9
	shl	$3, %r9			# r9 = N*8 (right/out row stride)
	mov	%r9, %rbx
	and	$-32, %rbx		# rbx = 4-wide column byte bound
	mov	%rcx, %r8
	shl	$3, %r8			# r8 = K*8 (left row stride)
	mov	\leftop, %r13		# left base = row 0 pointer
	mov	\rightop, %r15		# right base (fixed)
	mov	\outop, %r14		# out base = row 0 pointer
	xor	%r12, %r12		# i = 0
.Li\@:
	cmp	%rdi, %r12
	jge	.Lidone\@
	xor	%r11, %r11		# column byte offset = 0

	# --- 4-wide vector loop over columns ---
.Lvcol\@:
	cmp	%rbx, %r11
	jge	.Lvdone\@
	vxorpd	%ymm0, %ymm0, %ymm0	# acc = +0.0
	mov	%r13, %rax		# pL = &left[i][0]
	mov	%r15, %rdx
	add	%r11, %rdx		# pR = &right[0][jb]
	xor	%r10, %r10		# k = 0
.Lvk\@:
	cmp	%rcx, %r10
	jge	.Lvkdone\@
	vmovupd	(%rdx), %ymm1		# right[k][jb..jb+3]
	vbroadcastsd (%rax), %ymm2	# left[i][k] in all lanes
	vmulpd	%ymm1, %ymm2, %ymm1	# product rounds first (no FMA)
	vaddpd	%ymm1, %ymm0, %ymm0	# then add, strictly in k order
	add	%r9, %rdx		# pR += N*8
	add	$8, %rax		# pL += 8
	inc	%r10
	jmp	.Lvk\@
.Lvkdone\@:
	vmovupd	%ymm0, (%r14,%r11)	# out[i][jb..jb+3]
	add	$32, %r11
	jmp	.Lvcol\@
.Lvdone\@:

	# --- scalar remainder (N mod 4 columns; whole row if N < 4) ---
.Lscol\@:
	cmp	%r9, %r11
	jge	.Lsdone\@
	vxorpd	%xmm0, %xmm0, %xmm0	# acc = +0.0
	mov	%r13, %rax		# pL = &left[i][0]
	mov	%r15, %rdx
	add	%r11, %rdx		# pR = &right[0][j]
	xor	%r10, %r10		# k = 0
.Lsk\@:
	cmp	%rcx, %r10
	jge	.Lskdone\@
	vmovsd	(%rax), %xmm1		# left[i][k]
	vmulsd	(%rdx), %xmm1, %xmm1	# * right[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	%r9, %rdx
	add	$8, %rax
	inc	%r10
	jmp	.Lsk\@
.Lskdone\@:
	vmovsd	%xmm0, (%r14,%r11)	# out[i][j]
	add	$8, %r11
	jmp	.Lscol\@
.Lsdone\@:

	add	%r8, %r13		# next left row  (+= K*8)
	add	%r9, %r14		# next out row   (+= N*8)
	inc	%r12
	jmp	.Li\@
.Lidone\@:
	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$48, %rsp

	# spill register arguments to locals; stack args stay in frame
	mov	%rdi, -48(%rbp)		# ni
	mov	%rsi, -56(%rbp)		# nj
	mov	%rdx, -64(%rbp)		# nk
	mov	%rcx, -72(%rbp)		# nl
	mov	%r8,  -80(%rbp)		# nm
	mov	%r9,  -88(%rbp)		# E

	# Phase 1: E = A*B,  M=ni, K=nk, N=nj
	MMPHASE	-48(%rbp), -64(%rbp), -56(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)

	# Phase 2: F = C*D,  M=nj, K=nm, N=nl
	MMPHASE	-56(%rbp), -80(%rbp), -72(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

	# Phase 3: G = E*F,  M=ni, K=nj, N=nl
	MMPHASE	-48(%rbp), -56(%rbp), -72(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

	vzeroupper
	add	$48, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
