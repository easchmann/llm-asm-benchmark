# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# for (long i = 0; i < m; i++) s[i] = 0.0;
# for (long i = 0; i < n; i++) {
#     q[i] = 0.0;
#     for (long j = 0; j < m; j++) {
#         s[j] += r[i] * A[i*m + j];
#         q[i] += A[i*m + j] * p[j];
#     }
# }
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) but not AVX-512.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Args: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
	#       8(%rsp) = r (7th argument on the stack).
	mov	8(%rsp), %r10		# r10 = r

	# r11 = m & ~3  (end of the 4-wide vector part)
	mov	%rdi, %r11
	and	$-4, %r11

	# ---- clear s ----
	xor	%rax, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmp	%r11, %rax		# j >= (m & ~3) ?
	jae	.Lzero_vec_done
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lzero_vec
.Lzero_vec_done:
	vxorpd	%xmm1, %xmm1, %xmm1
.Lzero_scalar:
	cmp	%rdi, %rax		# j >= m ?
	jae	.Lzero_scalar_done
	vmovsd	%xmm1, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lzero_scalar
.Lzero_scalar_done:

	test	%rsi, %rsi		# n == 0? (defensive; n >= 1 by spec)
	je	.Ldone

	# ---- row loop: rdx = &A[i*m], r10 = &r[i], r8 = &q[i] ----
.Lrows:
	vxorpd	%ymm2, %ymm2, %ymm2	# q accumulator (vector part)
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] in every lane
	xor	%rax, %rax		# j = 0

.Lvec:
	cmp	%r11, %rax		# j >= (m & ~3) ?
	jae	.Lvec_done
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%r9,%rax,8), %ymm1	# p[j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# A * p
	vaddpd	%ymm1, %ymm2, %ymm2	# q dot product +=
	vmovupd	(%rcx,%rax,8), %ymm4	# s[j..j+3]
	vmulpd	%ymm3, %ymm0, %ymm5	# A * r[i]  (ymm0 still holds A)
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lvec
.Lvec_done:
	# horizontal reduction of ymm2 (a0 a1 a2 a3) -> xmm0 = a0+a1+a2+a3
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2	# (a0+a2, a1+a3)
	vhaddpd	%xmm2, %xmm2, %xmm0	# (sum, -)

	mov	%r11, %rax		# scalar tail: j = (m & ~3)

.Lscalar:
	cmp	%rdi, %rax		# j >= m ?
	jae	.Lscalar_done
	vmovsd	(%rdx,%rax,8), %xmm1	# A[i][j]
	vmovapd	%xmm1, %xmm4		# keep A for the s update
	vmulsd	(%r9,%rax,8), %xmm1, %xmm1   # A * p[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# q[i] +=
	vmulsd	%xmm3, %xmm4, %xmm4	# A * r[i]   (xmm3 low lane = r[i])
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4  # s[j] +=
	vmovsd	%xmm4, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lscalar
.Lscalar_done:

	# q[i] = sum
	vmovsd	%xmm0, (%r8)

	# advance: rdx += 8*m, r10 += 8, r8 += 8, --n
	mov	%rdi, %rax
	shl	$3, %rax
	add	%rax, %rdx
	add	$8, %r10
	add	$8, %r8
	dec	%rsi
	jnz	.Lrows

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg
