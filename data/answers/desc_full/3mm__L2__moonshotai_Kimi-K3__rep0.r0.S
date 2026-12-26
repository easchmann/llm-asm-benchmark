# void mm3(long ni,long nj,long nk,long nl,long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# G = (A B)(C D), computed as:
#   E = A B   (ni x nj)
#   F = C D   (nj x nl)
#   G = E F   (ni x nl)
#
# System V args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# stack args:    A B F C D G
# After 6 pushes below: A=56(%rsp) B=64 F=72 C=80 D=88 G=96

	.text

# ------------------------------------------------------------------
# MATMUL:  Z(m x n) = X(m x k) * Y(k x n), row-major double
#   in:  r10 = m, r11 = X, r12 = k, r13 = Y, r14 = n, r15 = Z
#   clobbers: rax, rbx, rbp, rdx, r10-r15, ymm0-ymm3
#   preserves: rdi, rsi, rcx, r8, r9
#
# Z[i][j] = sum_{kk} X[i][kk] * Y[kk][j]
# Vectorize over j (4 doubles per iter), scalar tail for n % 4.
# ------------------------------------------------------------------
	.macro MATMUL
	xor	%eax, %eax		# i = 0
1:
	cmp	%r10, %rax
	jge	9f			# i >= m : done

	# ---- zero row Z[i] (r15 points to current row of Z) ----
	xor	%ebp, %ebp		# j = 0
	vxorpd	%ymm3, %ymm3, %ymm3
2:					# vector zeroing
	lea	4(%rbp), %rdx
	cmp	%r14, %rdx
	jg	3f
	vmovupd	%ymm3, (%r15,%rbp,8)
	add	$4, %rbp
	jmp	2b
3:					# scalar zeroing tail
	cmp	%r14, %rbp
	jge	4f
	vmovsd	%xmm3, (%r15,%rbp,8)
	inc	%rbp
	jmp	3b

	# ---- accumulate over kk ----
4:
	xor	%ebx, %ebx		# kk = 0
5:
	cmp	%r12, %rbx
	jge	8f			# kk >= k : next i
	mov	%rax, %rdx
	imul	%r12, %rdx
	add	%rbx, %rdx		# i*k + kk
	vbroadcastsd (%r11,%rdx,8), %ymm0	# X[i][kk] in all lanes

	xor	%ebp, %ebp		# j = 0
6:					# vector loop over j
	lea	4(%rbp), %rdx
	cmp	%r14, %rdx
	jg	7f			# j+4 > n : tail
	mov	%rbx, %rdx
	imul	%r14, %rdx
	add	%rbp, %rdx		# kk*n + j
	vmovupd	(%r13,%rdx,8), %ymm1	# Y[kk][j..j+3]
	vmovupd	(%r15,%rbp,8), %ymm2	# Z[i][j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r15,%rbp,8)
	add	$4, %rbp
	jmp	6b

7:					# scalar tail over j
	cmp	%r14, %rbp
	jge	77f
	mov	%rbx, %rdx
	imul	%r14, %rdx
	add	%rbp, %rdx
	vmovsd	(%r13,%rdx,8), %xmm1	# Y[kk][j]
	vmovsd	(%r15,%rbp,8), %xmm2	# Z[i][j]
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r15,%rbp,8)
	inc	%rbp
	jmp	7b

77:
	inc	%rbx			# kk++
	jmp	5b

8:
	lea	(%r15,%r14,8), %r15	# advance Z row pointer by n doubles
	inc	%rax			# i++
	jmp	1b
9:
	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# ---- E = A * B : m=ni, k=nk, n=nj ----
	mov	%rdi, %r10		# m  = ni
	mov	56(%rsp), %r11		# X  = A
	mov	%rdx, %r12		# k  = nk
	mov	64(%rsp), %r13		# Y  = B
	mov	%rsi, %r14		# n  = nj
	mov	%r9, %r15		# Z  = E
	MATMUL

	# ---- F = C * D : m=nj, k=nm, n=nl ----
	mov	%rsi, %r10		# m  = nj
	mov	80(%rsp), %r11		# X  = C
	mov	%r8, %r12		# k  = nm
	mov	88(%rsp), %r13		# Y  = D
	mov	%rcx, %r14		# n  = nl
	mov	72(%rsp), %r15		# Z  = F
	MATMUL

	# ---- G = E * F : m=ni, k=nj, n=nl ----
	mov	%rdi, %r10		# m  = ni
	mov	%r9, %r11		# X  = E
	mov	%rsi, %r12		# k  = nj
	mov	72(%rsp), %r13		# Y  = F
	mov	%rcx, %r14		# n  = nl
	mov	96(%rsp), %r15		# Z  = G
	MATMUL

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
