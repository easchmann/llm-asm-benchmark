# void trmm(long m, long n, double alpha, const double *A, double *B)
# B = alpha * A^T * B, A unit lower triangular (row-major, only k>i used),
# B is m x n row-major, overwritten in place.
#
# Arguments (SysV): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
#
# Register usage:
#   r8  = m
#   r9  = n
#   r10 = m*8  (byte stride of A rows)
#   r11 = n*8  (byte stride of B rows)
#   r12 = j    (current column index)
#   r13 = B + j*8 (column base pointer)
#   r14 = pointer to B[i][j]
#   r15 = pointer to A[i][i] (diagonal)
#   rbx = i
#   rax = pointer to A[k][i]
#   rsi = pointer to B[k][j]
#   rdi = remaining k count

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	movq	%rdi, %r8
	movq	%rsi, %r9
	leaq	(,%r8,8), %r10
	leaq	(,%r9,8), %r11

	vbroadcastsd	%xmm0, %ymm0          # ymm0 = alpha (broadcast)

	xorl	%r12d, %r12d                  # j = 0
	movq	%rcx, %r13                    # r13 = B

# ---------------- Vector part: 4 columns at a time ----------------
.Lvec_col:
	leaq	4(%r12), %rax
	cmpq	%r9, %rax
	jg	.Lvec_end                     # fewer than 4 columns left

	movq	%r13, %r14                    # pBi = B + j*8  (i = 0)
	movq	%rdx, %r15                    # pDiag = A      (i = 0)
	xorl	%ebx, %ebx                    # i = 0

.Lvec_row:
	cmpq	%r8, %rbx
	jge	.Lvec_row_done

	vmovupd	(%r14), %ymm1                # acc = B[i][j..j+3]

	leaq	(%r15,%r10), %rax             # pAk = &A[i+1][i]
	leaq	(%r14,%r11), %rsi             # pBk = &B[i+1][j]
	movq	%r8, %rdi
	subq	%rbx, %rdi
	decq	%rdi                          # cnt = m - i - 1
	jz	.Lvec_store

.Lvec_k:
	vbroadcastsd	(%rax), %ymm2          # a = A[k][i]
	vmulpd	(%rsi), %ymm2, %ymm3           # t = a * B[k][j..j+3]
	vaddpd	%ymm3, %ymm1, %ymm1            # acc += t
	addq	%r10, %rax
	addq	%r11, %rsi
	decq	%rdi
	jnz	.Lvec_k

.Lvec_store:
	vmulpd	%ymm0, %ymm1, %ymm1           # acc *= alpha
	vmovupd	%ymm1, (%r14)                 # B[i][j..j+3] = acc

	addq	%r11, %r14                    # next row of B
	addq	%r10, %r15                    # next diagonal: + m*8 + 8
	addq	$8, %r15
	incq	%rbx
	jmp	.Lvec_row

.Lvec_row_done:
	addq	$32, %r13                     # j += 4 (byte offset)
	addq	$4, %r12
	jmp	.Lvec_col

.Lvec_end:
	vzeroupper                            # avoid AVX/SSE transition penalty

# ---------------- Scalar tail: remaining columns one at a time ----------------
.Lscalar_start:
	cmpq	%r9, %r12
	jge	.Ldone

	movq	%r13, %r14                    # pBi = B + j*8
	movq	%rdx, %r15                    # pDiag = A
	xorl	%ebx, %ebx

.Lsc_row:
	cmpq	%r8, %rbx
	jge	.Lsc_col_next

	movsd	(%r14), %xmm1                 # acc = B[i][j]

	leaq	(%r15,%r10), %rax             # pAk = &A[i+1][i]
	leaq	(%r14,%r11), %rsi             # pBk = &B[i+1][j]
	movq	%r8, %rdi
	subq	%rbx, %rdi
	decq	%rdi
	jz	.Lsc_store

.Lsc_k:
	movsd	(%rax), %xmm2
	mulsd	(%rsi), %xmm2
	addsd	%xmm2, %xmm1
	addq	%r10, %rax
	addq	%r11, %rsi
	decq	%rdi
	jnz	.Lsc_k

.Lsc_store:
	mulsd	%xmm0, %xmm1                  # acc *= alpha
	movsd	%xmm1, (%r14)

	addq	%r11, %r14
	addq	%r10, %r15
	addq	$8, %r15
	incq	%rbx
	jmp	.Lsc_row

.Lsc_col_next:
	addq	$8, %r13
	incq	%r12
	jmp	.Lscalar_start

.Ldone:
	ret

	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
