# mm3.S
# Computes G = (A*B)*(C*D) via three matrix products:
#   E = A*B   (ni x nk) * (nk x nj)    -> E is ni x nj
#   F = C*D   (nj x nm) * (nm x nl)    -> F is nj x nl
#   G = E*F   (ni x nj) * (nj x nl)    -> G is ni x nl
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512, no FMA needed).

	.text
	.globl	mm3
	.type	mm3, @function

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# Stack args:    A, B, F, C, D, G  (in that order, after return address)
# ---------------------------------------------------------------------------
mm3:
	sub	$104, %rsp

	# stash everything in the local frame
	mov	%rdi, 0(%rsp)		# ni
	mov	%rsi, 8(%rsp)		# nj
	mov	%rdx, 16(%rsp)		# nk
	mov	%rcx, 24(%rsp)		# nl
	mov	%r8,  32(%rsp)		# nm
	mov	%r9,  40(%rsp)		# E

	mov	112(%rsp), %rax		# A
	mov	%rax, 48(%rsp)
	mov	120(%rsp), %rax		# B
	mov	%rax, 56(%rsp)
	mov	128(%rsp), %rax		# F
	mov	%rax, 64(%rsp)
	mov	136(%rsp), %rax		# C
	mov	%rax, 72(%rsp)
	mov	144(%rsp), %rax		# D
	mov	%rax, 80(%rsp)
	mov	152(%rsp), %rax		# G
	mov	%rax, 88(%rsp)

	# ---- E = A * B : M=ni, N=nj, K=nk --------------------------------
	mov	40(%rsp), %rdi		# destination E
	mov	48(%rsp), %rsi		# A
	mov	56(%rsp), %rdx		# B
	mov	0(%rsp),  %rcx		# M  = ni
	mov	8(%rsp),  %r8		# N  = nj
	mov	16(%rsp), %r9		# K  = nk
	call	mm_kernel

	# ---- F = C * D : M=nj, N=nl, K=nm --------------------------------
	mov	64(%rsp), %rdi		# destination F
	mov	72(%rsp), %rsi		# C
	mov	80(%rsp), %rdx		# D
	mov	8(%rsp),  %rcx		# M  = nj
	mov	24(%rsp), %r8		# N  = nl
	mov	32(%rsp), %r9		# K  = nm
	call	mm_kernel

	# ---- G = E * F : M=ni, N=nl, K=nj --------------------------------
	mov	88(%rsp), %rdi		# destination G
	mov	40(%rsp), %rsi		# E
	mov	64(%rsp), %rdx		# F
	mov	0(%rsp),  %rcx		# M  = ni
	mov	24(%rsp), %r8		# N  = nl
	mov	8(%rsp),  %r9		# K  = nj
	call	mm_kernel

	add	$104, %rsp
	ret
	.size	mm3, .-mm3

# ---------------------------------------------------------------------------
# Internal kernel:  C = A * B
#   rdi = C (M x N, row-major, fully written)
#   rsi = A (M x K, row-major)
#   rdx = B (K x N, row-major)
#   rcx = M, r8 = N, r9 = K   (all >= 1)
#
# For each row i of C: zero it, then C[i][:] += A[i][k] * B[k][:] for all k.
# Inner accumulation is 4-wide (256-bit AVX); 1..3 leftover columns are
# handled with scalar loops. Everything uses VEX encodings (AVX1 only).
# ---------------------------------------------------------------------------
	.type	mm_kernel, @function
mm_kernel:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$56, %rsp

	mov	%rdi, 0(%rsp)		# C
	mov	%rsi, 8(%rsp)		# A
	mov	%rdx, 16(%rsp)		# B
	mov	%rcx, 24(%rsp)		# M
	mov	%r8,  32(%rsp)		# N
	mov	%r9,  40(%rsp)		# K

	mov	%rsi, %r12		# r12 = current row of A
	mov	%rdi, %r13		# r13 = current row of C
	xor	%r14, %r14		# r14 = i
	mov	%r8,  %r11
	shl	$3,   %r11		# r11 = N*8 : byte stride of B rows / C rows

	# ---------------- row loop ----------------
.Li_loop:
	# zero the C row (N doubles at [r13])
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	32(%rsp), %rcx		# N
	mov	%r13, %rax
.Lzero_vec:
	cmp	$4, %rcx
	jb	.Lzero_tail
	vmovups	%ymm0, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lzero_vec
.Lzero_tail:
	test	%rcx, %rcx
	jz	.Lzero_done
	vmovsd	%xmm0, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lzero_tail
.Lzero_done:

	xor	%ebx, %ebx		# rbx = j offset of current 4-wide block

	# ---------------- vector j blocks (4 columns at a time) --------
.Ljvec:
	mov	32(%rsp), %rcx		# N
	lea	4(%rbx), %rax
	cmp	%rcx, %rax
	jg	.Lscalar		# fewer than 4 columns left -> scalar

	vxorpd	%ymm4, %ymm4, %ymm4	# accumulator for columns j..j+3
	mov	16(%rsp), %rdx		# rdx = B
	lea	(%rdx,%rbx,8), %rdx	# rdx = B + joff  (row k added each step)
	mov	%r12, %r9		# r9 = &A[i][0]
	mov	40(%rsp), %r10		# r10 = K
.Lkvec:
	vbroadcastsd	(%r9), %ymm0	# A[i][k] in all lanes
	vmovupd	(%rdx), %ymm1		# B[k][j..j+3]
	vmulpd	%ymm1, %ymm1, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	add	$8, %r9
	add	%r11, %rdx		# next row of B
	dec	%r10
	jnz	.Lkvec

	vmovups	%ymm4, (%r13,%rbx,8)
	add	$4, %rbx
	jmp	.Ljvec

	# ---------------- scalar tail columns ----------------
.Lscalar:
	mov	32(%rsp), %rcx		# N
	cmp	%rcx, %rbx
	jge	.Lnext_i
	vxorpd	%xmm2, %xmm2, %xmm2	# acc = 0.0
	mov	16(%rsp), %rdx		# rdx = B
	lea	(%rdx,%rbx,8), %rdx	# rdx = &B[0][j]
	xor	%r15, %r15		# r15 = k
.Lksc:
	vmovsd	(%rdx), %xmm1		# B[k][j]
	vmovsd	(%r12,%r15,8), %xmm0	# A[i][k]
	vmulsd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	add	%r11, %rdx
	inc	%r15
	cmp	40(%rsp), %r15		# k < K ?
	jne	.Lksc

	vmovsd	%xmm2, (%r13,%rbx,8)
	inc	%rbx
	jmp	.Lscalar

.Lnext_i:
	# advance to next row of A (K doubles) and C (N doubles)
	mov	40(%rsp), %rax
	shl	$3, %rax
	add	%rax, %r12
	add	%r11, %r13
	inc	%r14
	cmp	24(%rsp), %r14		# i < M ?
	jne	.Li_loop

	add	$56, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	mm_kernel, .-mm_kernel

	.section .note.GNU-stack,"",@progbits
