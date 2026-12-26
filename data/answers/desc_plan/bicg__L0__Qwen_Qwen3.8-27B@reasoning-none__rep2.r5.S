	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rcx,   %r12      # r12 = s
	movq    %r8,    %r13      # r13 = q
	movq    %r9,    %rbx      # rbx  = p
	movq    %rdx,   %r15      # r15 = A
	movq    40(%rsp), %r14    # r14 = r (6th arg, at original rsp+8, now rsp+8+32=40)

	vzeroupper

	# Zero s[0..m-1]
	# Vector part: 4 doubles at a time
	movq    %rdi, %rax
	shrq    $2, %rax
	jz      .Lzero_scal
	vpxor   %ymm0, %ymm0, %ymm0
	movq    $0, %rcx
.Lzvec:
	vmovupd %ymm0, 0(%r12,%rcx)
	addq    $32, %rcx
	decq    %rax
	jnz     .Lzvec
.Lzero_scal:
	# Scalar remainder
	movq    %rdi, %rax
	movq    $4, %rdx
	divq    %rdx
	testq   %rdx, %rdx
	jz      .Lzero_end
	shlq    $5, %rax
	vxorps  %xmm1, %xmm1, %xmm1
.Lzscal:
	movsd   %xmm1, 0(%r12,%rax)
	addq    $8, %rax
	decq    %rdx
	jnz     .Lzscal
.Lzero_end:

	# Outer loop over i
	movq    $0, %rcx
	cmpq    %rsi, %rcx
	je      .Lend

.Louter:
	vxorps  %xmm1, %xmm1, %xmm1        # q_acc = 0
	movsd   0(%r14,%rcx,8), %xmm5      # xmm5 = r[i]
	vpbroadcastsd %ymm4, %xmm5         # ymm4 = r[i] broadcast to all 4 lanes

	movq    %rcx, %rax
	imulq   %rdi, %rax
	leaq    0(%r15,%rax,8), %rdx       # rdx = &A[i*m]

	# Inner loop over j (vector part: 4 at a time)
	movq    %rdi, %rax
	shrq    $2, %rax
	jz      .Liscl
	movq    $0, %r8
.Livec:
	vmovupd 0(%rdx,%r8), %ymm2         # ymm2 = A[i*m + j..j+3]
	vmovupd 0(%r12,%r8), %ymm0         # ymm0 = s[j..j+3]
	vmovupd 0(%rbx,%r8), %ymm3         # ymm3 = p[j..j+3]

	# s[j..j+3] += r[i] * A[i*m + j..j+3]
	vmulpd  %ymm4, %ymm2, %ymm6        # ymm6 = r[i] * A_row
	vaddpd  %ymm0, %ymm6, %ymm6        # ymm6 = s + r[i]*A
	vmovupd %ymm6, 0(%r12,%r8)         # store s[j..j+3]

	# q[i] += dot(A_row[j..j+3], p[j..j+3])
	vmulpd  %ymm2, %ymm3, %ymm7        # ymm7 = A_row * p
	vextractf128 $1, %ymm7, %xmm8      # xmm8 = high 128 bits of ymm7
	addpd   %xmm8, %xmm7               # xmm7 = low + high (element-wise: 2 pairs)
	vunpckhpd %xmm7, %xmm7, %xmm8      # xmm8 = [a1, a3] from pairs
	vunpcklpd %xmm7, %xmm7, %xmm7      # xmm7 = [a0, a2] from pairs
	addpd   %xmm8, %xmm7               # xmm7 = [a0+a2, a1+a3]
	addsd   %xmm7, %xmm1               # q_acc += (a0+a2+a1+a3)

	addq    $32, %r8
	decq    %rax
	jnz     .Livec
.Liscl:

	# Inner loop over j (scalar remainder)
	movq    %rdi, %rax
	movq    $4, %rdx
	divq    %rdx
	testq   %rdx, %rdx
	jz      .Lidone
	shlq    $5, %rax
.Liscll:
	movsd   0(%rdx,%rax), %xmm2        # xmm2 = A[i*m + j]
	movsd   0(%r12,%rax), %xmm0        # xmm0 = s[j]
	movsd   0(%rbx,%rax), %xmm3        # xmm3 = p[j]

	# s[j] += r[i] * A[i*m + j]
	mulsd   %xmm5, %xmm2               # xmm2 = r[i] * A
	addsd   %xmm2, %xmm0               # xmm0 = s + r[i]*A
	movsd   %xmm0, 0(%r12,%rax)        # store s[j]

	# q[i] += A[i*m + j] * p[j]
	mulsd   %xmm2, %xmm3               # Hmm, xmm2 was overwritten? No, xmm2 = r[i]*A now.
	# We need A * p, not (r[i]*A) * p. Let's reload.
	movsd   0(%rdx,%rax), %xmm2        # xmm2 = A[i*m + j]
	movsd   0(%rbx,%rax), %xmm3        # xmm3 = p[j]
	mulsd   %xmm2, %xmm3               # xmm3 = A * p
	addsd   %xmm3, %xmm1               # q_acc += A * p

	addq    $8, %rax
	decq    %rdx
	jnz     .Liscll
.Lidone:

	movsd   %xmm1, 0(%r13,%rcx,8)      # q[i] = q_acc
	incq    %rcx
	cmpq    %rsi, %rcx
	jne     .Louter
.Lend:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	retq
	.size bicg, .-bicg
