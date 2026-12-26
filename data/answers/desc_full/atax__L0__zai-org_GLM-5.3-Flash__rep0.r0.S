# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# for (long j = 0; j < n; j++) y[j] = 0.0;
# for (long i = 0; i < m; i++) {
#     tmp[i] = 0.0;
#     for (long j = 0; j < n; j++) tmp[i] += A[i*n + j] * x[j];
#     for (long j = 0; j < n; j++) y[j]    += A[i*n + j] * tmp[i];
# }
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX for the zeroing and the AXPY (y += row * tmp[i]) loop;
# the dot product is done in scalar order so tmp[i] is bit-exact
# with the C reference summation order.

	.text
	.globl	atax
	.type	atax, @function
atax:
	push	%rbx				# callee-saved scratch

	# Register map (System V):
	#   %rdi = m   %rsi = n   %rdx = A   %rcx = x   %r8 = y   %r9 = tmp
	#   %r10 = i   %r11 = &A[i*n + 0]     %rax = j (loop index)
	#   %rbx = n & ~3  (4-element vector loop bound)
	#   %xmm0/%ymm0, %xmm1, %ymm1 = data
	#   %xmm3/%ymm3 = zero (for clearing y)
	#   %ymm2 = broadcast of tmp[i]

	# %rbx = (n / 4) * 4 : elements handled by the 4-wide loop
	mov	%rsi, %rbx
	andq	$-4, %rbx

	vpxor	%xmm3, %xmm3, %xmm3		# %xmm3 = 0.0 (and upper bits clear)

	# ------------------------------------------------------------------
	# y[j] = 0.0 for all j
	# ------------------------------------------------------------------
	xor	%eax, %eax
.Lzero_vec:
	cmp	%rbx, %rax
	jae	.Lzero_tail
	vmovupd	%ymm3, (%r8,%rax,8)
	add	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	cmp	%rsi, %rax
	jae	.Lzero_done
	vmovsd	%xmm3, (%r8,%rax,8)
	inc	%rax
	jmp	.Lzero_tail
.Lzero_done:

	# ------------------------------------------------------------------
	# main loop over rows i = 0 .. m-1
	# ------------------------------------------------------------------
	mov	%rdx, %r11			# %r11 = &A[0] (row i = 0)
	xor	%r10d, %r10d			# i = 0
.Lrow_loop:
	cmp	%rdi, %r10
	jae	.Ldone

	# ---- tmp[i] = sum_j A[i*n + j] * x[j]  (strict left-to-right order) ----
	pxor	%xmm0, %xmm0			# acc = 0.0
	xor	%eax, %eax
.Ldot:
	cmp	%rsi, %rax
	jae	.Ldot_done
	vmovsd	(%rcx,%rax,8), %xmm1		# x[j]
	vmulsd	(%r11,%rax,8), %xmm1, %xmm1	# x[j] * A[i*n+j]
	vaddsd	%xmm1, %xmm0, %xmm0		# acc += product
	inc	%rax
	jmp	.Ldot
.Ldot_done:
	vmovsd	%xmm0, (%r9,%r10,8)		# tmp[i] = acc

	# ---- y[j] += A[i*n + j] * tmp[i]  for all j ----
	vbroadcastsd	(%r9,%r10,8), %ymm2	# %ymm2 = tmp[i] in all lanes

	xor	%eax, %eax
.Laxpy_vec:
	cmp	%rbx, %rax
	jae	.Laxpy_tail
	vmovupd	(%r8,%rax,8), %ymm0		# y[j..j+3]
	vmulpd	(%r11,%rax,8), %ymm2, %ymm1	# A * tmp[i]
	vaddpd	%ymm1, %ymm0, %ymm0		# y + A * tmp[i]
	vmovupd	%ymm0, (%r8,%rax,8)
	add	$4, %rax
	jmp	.Laxpy_vec
.Laxpy_tail:
	cmp	%rsi, %rax
	jae	.Laxpy_done
	vmovsd	(%r11,%rax,8), %xmm0		# A[i*n+j]
	vmulsd	(%r9,%r10,8), %xmm0, %xmm0	# * tmp[i]
	vaddsd	(%r8,%rax,8), %xmm0, %xmm0	# + y[j]
	vmovsd	%xmm0, (%r8,%rax,8)		# y[j] = ...
	inc	%rax
	jmp	.Laxpy_tail
.Laxpy_done:

	# advance to next row: %r11 += n * sizeof(double)
	inc	%r10
	lea	(%r11,%rsi,8), %r11
	jmp	.Lrow_loop

.Ldone:
	addq	$0, %rsp			# (no-op, keeps layout explicit)
	vzeroupper
	pop	%rbx
	ret
.Lfunc_end:
	.size	atax, .Lfunc_end - atax
