# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9, alpha=xmm0, beta=xmm1
#
# AVX, 256-bit, separate mul/add. Vector over columns (4 doubles), scalar tail.
#
# Bug fix: the previous version used vmulps/vaddps (single precision) on
# double data. All packed float ops now use pd (vmulpd/vaddpd); scalar
# ops already used sd and were correct.

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	push	%rbx
	push	%rbp

	# rbx = nj & -4  (end of the 4-wide vector part, in elements)
	mov	%rsi, %rbx
	and	$-4, %rbx

	# ymm5 = beta broadcast to 4 lanes
	vbroadcastsd %xmm1, %ymm5

	# rdi = remaining rows (counting down), rcx = current C row start,
	# r8  = current A row start, rdx = nk, rsi = nj, r9 = B (unchanged).
.Lrow_loop:
	# rbp = current C row start; advance rcx to next C row (rcx += 8*nj)
	mov	%rcx, %rbp
	lea	(%rcx,%rsi,8), %rcx

	# ---- scale row by beta -------------------------------------------
	# vector part: j = 0 .. rbx step 4
	xor	%eax, %eax
.Lscale_vec:
	cmp	%rbx, %rax
	jae	.Lscale_scl
	vmovups	(%rbp,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovups	%ymm3, (%rbp,%rax,8)
	add	$4, %rax
	jmp	.Lscale_vec

	# scalar part: j = rbx .. nj-1
.Lscale_scl:
	cmp	%rsi, %rax
	jae	.Lscale_end
	vmovsd	(%rbp,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbp,%rax,8)
	add	$1, %rax
	jmp	.Lscale_scl

.Lscale_end:
	# ---- accumulate over k -------------------------------------------
	xor	%r11d, %r11d		# k = 0
	mov	%r9, %r10		# r10 = row k of B
.Lk_loop:
	cmp	%rdx, %r11
	jae	.Lk_end

	# ymm2 = broadcast(alpha * A[i][k])
	vmovsd	(%r8,%r11,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2

	# vector part over columns
	xor	%eax, %eax
.Lj_vec:
	cmp	%rbx, %rax
	jae	.Lj_scl
	vmovups	(%rbp,%rax,8), %ymm3	# C[i][j..j+3]
	vmovups	(%r10,%rax,8), %ymm4	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovups	%ymm3, (%rbp,%rax,8)
	add	$4, %rax
	jmp	.Lj_vec

	# scalar tail over columns
.Lj_scl:
	cmp	%rsi, %rax
	jae	.Lj_end
	vmovsd	(%rbp,%rax,8), %xmm3	# C[i][j]
	vmovsd	(%r10,%rax,8), %xmm4	# B[k][j]
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rbp,%rax,8)
	add	$1, %rax
	jmp	.Lj_scl

.Lj_end:
	# advance to row k+1 of B (r10 += 8*nj)
	lea	(%r10,%rsi,8), %r10
	add	$1, %r11
	jmp	.Lk_loop

.Lk_end:
	# advance to row i+1 of A (r8 += 8*nk)
	lea	(%r8,%rdx,8), %r8
	dec	%rdi
	jnz	.Lrow_loop

	pop	%rbp
	pop	%rbx
	vzeroupper
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbrities_hint
	.section	.note.GNU-stack,"",@progbits
```
