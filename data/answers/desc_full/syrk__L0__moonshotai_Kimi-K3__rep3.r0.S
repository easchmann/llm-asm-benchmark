	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# For each i, for each j <= i:
#   C[i*n+j] = beta*C[i*n+j] + alpha * dot(A[i*m+..], A[j*m+..])
# The dot products are vectorized over k with AVX, and 4 rows j are
# processed per block (independent FMA accumulators, row i loaded once).

syrk:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %r14
	and	$-4, %r14		# r14 = m & ~3 (vector k limit)

	xor	%ebx, %ebx		# i = 0
.L_i_loop:
	cmp	%rdi, %rbx
	jge	.L_done

	mov	%rbx, %rax
	imul	%rsi, %rax
	lea	(%rcx,%rax,8), %r12	# r12 = &A[i*m]

	mov	%rbx, %rax
	imul	%rdi, %rax
	lea	(%rdx,%rax,8), %r13	# r13 = &C[i*n]

	xor	%r15d, %r15d		# j0 = 0

#---------------------------------------------------------------------
.L_jblock_check:
	lea	1(%rbx), %rax
	sub	%r15, %rax		# remaining = i+1 - j0
	cmp	$4, %rax
	jl	.L_jsingles

	# --- block of 4 j rows: j0..j0+3 ---
	mov	%r15, %rax
	imul	%rsi, %rax
	lea	(%rcx,%rax,8), %r8	# p0 = &A[j0*m]
	mov	%rsi, %rax
	shl	$3, %rax		# row stride in bytes
	lea	(%r8,%rax), %r9		# p1
	lea	(%r9,%rax), %rbp	# p2
	lea	(%rbp,%rax), %r10	# p3

	vxorpd	%ymm2, %ymm2, %ymm2	# acc0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc1
	vxorpd	%ymm4, %ymm4, %ymm4	# acc2
	vxorpd	%ymm5, %ymm5, %ymm5	# acc3

	xor	%r11d, %r11d		# k = 0
.L_k4_loop:
	cmp	%r14, %r11
	jae	.L_k4_vec_done
	vmovupd	(%r12,%r11,8), %ymm6	# A_i[k..k+3]
	vmovupd	(%r8,%r11,8), %ymm7
	vfmadd231pd %ymm7, %ymm6, %ymm2
	vmovupd	(%r9,%r11,8), %ymm7
	vfmadd231pd %ymm7, %ymm6, %ymm3
	vmovupd	(%rbp,%r11,8), %ymm7
	vfmadd231pd %ymm7, %ymm6, %ymm4
	vmovupd	(%r10,%r11,8), %ymm7
	vfmadd231pd %ymm7, %ymm6, %ymm5
	add	$4, %r11
	jmp	.L_k4_loop
.L_k4_vec_done:

	# scalar tail over k (m & 3 elements)
	vxorpd	%xmm8, %xmm8, %xmm8
	vxorpd	%xmm9, %xmm9, %xmm9
	vxorpd	%xmm10, %xmm10, %xmm10
	vxorpd	%xmm11, %xmm11, %xmm11
.L_ktail_loop:
	cmp	%rsi, %r11
	jae	.L_ktail_done
	vmovsd	(%r12,%r11,8), %xmm12
	vmovsd	(%r8,%r11,8), %xmm13
	vfmadd231sd %xmm13, %xmm12, %xmm8
	vmovsd	(%r9,%r11,8), %xmm13
	vfmadd231sd %xmm13, %xmm12, %xmm9
	vmovsd	(%rbp,%r11,8), %xmm13
	vfmadd231sd %xmm13, %xmm12, %xmm10
	vmovsd	(%r10,%r11,8), %xmm13
	vfmadd231sd %xmm13, %xmm12, %xmm11
	add	$1, %r11
	jmp	.L_ktail_loop
.L_ktail_done:

	# horizontal sums, add scalar tails -> dots in xmm2..xmm5 (low)
	vextractf128 $1, %ymm2, %xmm12
	vaddpd	%xmm12, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm12
	vaddsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm8, %xmm2, %xmm2	# d0

	vextractf128 $1, %ymm3, %xmm12
	vaddpd	%xmm12, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm12
	vaddsd	%xmm12, %xmm3, %xmm3
	vaddsd	%xmm9, %xmm3, %xmm3	# d1

	vextractf128 $1, %ymm4, %xmm12
	vaddpd	%xmm12, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm12
	vaddsd	%xmm12, %xmm4, %xmm4
	vaddsd	%xmm10, %xmm4, %xmm4	# d2

	vextractf128 $1, %ymm5, %xmm12
	vaddpd	%xmm12, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm12
	vaddsd	%xmm12, %xmm5, %xmm5
	vaddsd	%xmm11, %xmm5, %xmm5	# d3

	# ymm8 = [d0,d1,d2,d3]
	vunpcklpd %xmm3, %xmm2, %xmm8
	vunpcklpd %xmm5, %xmm4, %xmm9
	vinsertf128 $1, %xmm9, %ymm8, %ymm8

	vbroadcastsd %xmm0, %ymm9	# alpha
	vbroadcastsd %xmm1, %ymm10	# beta

	vmovupd	(%r13,%r15,8), %ymm11
	vmulpd	%ymm10, %ymm11, %ymm11	# beta*C
	vfmadd231pd %ymm8, %ymm9, %ymm11	# + alpha*dots
	vmovupd	%ymm11, (%r13,%r15,8)

	add	$4, %r15
	jmp	.L_jblock_check

#---------------------------------------------------------------------
.L_jsingles:
	lea	1(%rbx), %rax
	cmp	%rax, %r15
	jge	.L_i_next		# j0 >= i+1: row done

	# single-row dot product for j = r15
	mov	%r15, %rax
	imul	%rsi, %rax
	lea	(%rcx,%rax,8), %r8	# p0 = &A[j*m]

	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%r11d, %r11d
.L_sk_loop:
	cmp	%r14, %r11
	jae	.L_sk_vec_done
	vmovupd	(%r12,%r11,8), %ymm6
	vmovupd	(%r8,%r11,8), %ymm7
	vfmadd231pd %ymm7, %ymm6, %ymm2
	add	$4, %r11
	jmp	.L_sk_loop
.L_sk_vec_done:

	vxorpd	%xmm8, %xmm8, %xmm8
.L_st_loop:
	cmp	%rsi, %r11
	jae	.L_st_done
	vmovsd	(%r12,%r11,8), %xmm12
	vmovsd	(%r8,%r11,8), %xmm13
	vfmadd231sd %xmm13, %xmm12, %xmm8
	add	$1, %r11
	jmp	.L_st_loop
.L_st_done:

	vextractf128 $1, %ymm2, %xmm12
	vaddpd	%xmm12, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm12
	vaddsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm8, %xmm2, %xmm2	# dot

	vmovsd	(%r13,%r15,8), %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12	# beta*C
	vfmadd231sd %xmm2, %xmm0, %xmm12	# + alpha*dot
	vmovsd	%xmm12, (%r13,%r15,8)

	add	$1, %r15
	jmp	.L_jsingles

#---------------------------------------------------------------------
.L_i_next:
	add	$1, %rbx
	jmp	.L_i_loop

.L_done:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
