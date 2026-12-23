	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A (row-major n x n, element (i,j) at rsi + 8*(i*n+j))
# All vector/SSE registers and rax, rcx, rdx, r8-r11 are caller-saved:
# no callee-saved register is touched, no stack is used.

cholesky:
	lea	(,%rdi,8), %r11		# r11 = row stride in bytes (8*n)
	xor	%r8d, %r8d		# r8  = j = 0
	mov	%rsi, %r9		# r9  = &A[j][0]

.Lcol:
	cmp	%rdi, %r8
	jge	.Lsuccess		# j == n: all columns done
	mov	%r8, %rdx
	and	$-4, %rdx		# rdx = j rounded down to a multiple of 4

	# ---- d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 ----
	vmovsd	(%r9,%r8,8), %xmm0	# xmm0 = A[j][j]
	vxorpd	%ymm1, %ymm1, %ymm1	# vector accumulator
	xor	%ecx, %ecx		# k = 0
.Lsq4:
	cmp	%rdx, %rcx
	jge	.Lsq4done
	vmovupd	(%r9,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %rcx
	jmp	.Lsq4
.Lsq4done:
	# horizontal sum of ymm1 into low half of xmm1
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
.Lsq1:					# scalar remainder (j mod 4 elements)
	cmp	%r8, %rcx
	jge	.Lsq1done
	vmovsd	(%r9,%rcx,8), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%rcx
	jmp	.Lsq1
.Lsq1done:
	vsubsd	%xmm1, %xmm0, %xmm0	# xmm0 = d

	# ---- if !(d > 0) return j+1  (also catches NaN) ----
	vxorpd	%xmm3, %xmm3, %xmm3
	vucomisd %xmm3, %xmm0		# compare d with 0.0
	jbe	.Lfail			# d <= 0 or unordered (NaN)
	vsqrtsd %xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r8,8)	# A[j][j] = sqrt(d)

	# ---- for i = j+1 .. n-1: update A[i][j] ----
	lea	1(%r8), %r10		# r10 = i = j+1
	lea	(%r9,%r11), %rax	# rax = &A[i][0]
.Lrow:
	cmp	%rdi, %r10
	jge	.Lrowdone
	# dot = sum_{k=0}^{j-1} A[i][k] * A[j][k]
	vxorpd	%ymm1, %ymm1, %ymm1
	xor	%ecx, %ecx		# k = 0
.Ldot4:
	cmp	%rdx, %rcx
	jge	.Ldot4done
	vmovupd	(%r9,%rcx,8), %ymm2	# A[j][k..k+3]
	vmovupd	(%rax,%rcx,8), %ymm3	# A[i][k..k+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %rcx
	jmp	.Ldot4
.Ldot4done:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
.Ldot1:					# scalar remainder
	cmp	%r8, %rcx
	jge	.Ldot1done
	vmovsd	(%r9,%rcx,8), %xmm2
	vmovsd	(%rax,%rcx,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%rcx
	jmp	.Ldot1
.Ldot1done:
	# A[i][j] = (A[i][j] - dot) / A[j][j]   (xmm0 still holds A[j][j])
	vmovsd	(%rax,%r8,8), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vdivsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax,%r8,8)
	inc	%r10			# i++
	add	%r11, %rax		# next row
	jmp	.Lrow
.Lrowdone:
	inc	%r8			# j++
	add	%r11, %r9		# &A[j][0] += stride
	jmp	.Lcol

.Lfail:
	lea	1(%r8), %rax		# return j + 1
	vzeroupper
	ret
.Lsuccess:
	xor	%eax, %eax		# return 0
	vzeroupper
	ret

	.size	cholesky, .-cholesky
	.section .note.GNU-stack,"",@progbits
