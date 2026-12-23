	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function

# -------------------------------------------------------------------------
# MATMUL:  Out(M x N) = A(M x K) * B(K x N), all row-major, Out[i*N+j]
#          = sum_k A[i*K+k] * B[k*N+j], accumulated in ascending k order.
#
#   in:  %r8 = M, %r9 = N, %r10 = K
#        %r11 = A, %rsi = B, %rdi = Out
#   requires M >= 1, K >= 1, N >= 1
#   stack locals used:
#         0(%rsp) = N & -4        (columns done with 4-wide vectors)
#         8(%rsp) = vector-part end pointer for the current row
#        16(%rsp) = K*8
#        24(%rsp) = K
#        32(%rsp) = end-of-row pointer for the current row
#   clobbers: %rax %rcx %rdx %rdi %r10 %r11 %r15, %ymm0-2
#   preserves: %r8 %r9 %rsi
# -------------------------------------------------------------------------
	.macro	MATMUL
	mov	%r9, %rax
	and	$-4, %rax
	mov	%rax, 0(%rsp)		# n4 = N & -4
	lea	(,%r10,8), %rax
	mov	%rax, 16(%rsp)		# K*8
	mov	%r10, 24(%rsp)		# K
	mov	%r11, %rax		# rax = &A[i][0]
	mov	%rdi, %rdx		# rdx = &Out[i][0]
.Lrow\@:
	mov	%rsi, %r15		# r15 = &B[0][j] for current column
	mov	%rdx, %rcx		# rcx = &Out[i][j]
	mov	0(%rsp), %rdi
	lea	(%rdx,%rdi,8), %rdi
	mov	%rdi, 8(%rsp)		# end of vector part of this row
	lea	(%rdx,%r9,8), %rdi
	mov	%rdi, 32(%rsp)		# end of this row
.Lvec\@:
	cmp	8(%rsp), %rcx
	jae	.Ltail\@
	vxorpd	%ymm0, %ymm0, %ymm0	# acc[0..3] = 0
	mov	%rax, %rdi		# &A[i][k]
	mov	%r15, %r11		# &B[k][j]
	mov	24(%rsp), %r10		# k = K
.Lk4\@:
	vbroadcastsd (%rdi), %ymm1	# A[i][k] in all lanes
	vmulpd	(%r11), %ymm1, %ymm2	# A[i][k] * B[k][j..j+3]
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$8, %rdi
	lea	(%r11,%r9,8), %r11	# next row of B
	dec	%r10
	jne	.Lk4\@
	vmovupd	%ymm0, (%rcx)
	add	$32, %rcx
	add	$32, %r15
	jmp	.Lvec\@
.Ltail\@:				# scalar columns (N % 4 of them)
	cmp	32(%rsp), %rcx
	jae	.Lnextrow\@
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%rax, %rdi
	mov	%r15, %r11
	mov	24(%rsp), %r10
.Lk1\@:
	vmovsd	(%r11), %xmm1		# B[k][j]
	vmulsd	(%rdi), %xmm1, %xmm1	# * A[i][k]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rdi
	lea	(%r11,%r9,8), %r11
	dec	%r10
	jne	.Lk1\@
	vmovsd	%xmm0, (%rcx)
	add	$8, %rcx
	add	$8, %r15
	jmp	.Ltail\@
.Lnextrow\@:
	add	16(%rsp), %rax		# next row of A
	lea	(%rdx,%r9,8), %rdx	# next row of Out
	dec	%r8
	jne	.Lrow\@
	.endm

# -------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# regs: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# stack (at entry): +8=A +16=B +24=F +32=C +40=D +48=G
# after 6 pushes and sub $48:  +104=A +112=B +120=F +128=C +136=D +144=G
# -------------------------------------------------------------------------
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$48, %rsp

	mov	%rdi, %rbx		# ni
	mov	%rsi, %rbp		# nj
	mov	%rdx, %r12		# nk
	mov	%rcx, %r13		# nl
	mov	%r8,  %r14		# nm
	mov	%r9,  40(%rsp)		# E

	# E = A * B :  M=ni, N=nj, K=nk
	mov	%rbx, %r8
	mov	%rbp, %r9
	mov	%r12, %r10
	mov	104(%rsp), %r11		# A
	mov	112(%rsp), %rsi		# B
	mov	40(%rsp), %rdi		# E
	MATMUL

	# F = C * D :  M=nj, N=nl, K=nm
	mov	%rbp, %r8
	mov	%r13, %r9
	mov	%r14, %r10
	mov	128(%rsp), %r11		# C
	mov	136(%rsp), %rsi		# D
	mov	120(%rsp), %rdi		# F
	MATMUL

	# G = E * F :  M=ni, N=nl, K=nj
	mov	%rbx, %r8
	mov	%r13, %r9
	mov	%rbp, %r10
	mov	40(%rsp), %r11		# E
	mov	120(%rsp), %rsi		# F
	mov	144(%rsp), %rdi		# G
	MATMUL

	add	$48, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	vzeroupper
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
