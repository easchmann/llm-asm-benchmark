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
	pushq   %r10

	movq    %rcx,   %r12
	movq    %r8,    %r13
	movq    %r9,    %r10
	movq    %rdx,   %r15
	movq    8(%rsp), %r14

	vzeroupper

	# Zero s[0..m-1]
	movq    %rdi, %rax
	shrq    $2, %rax
	jz      .Lzero_scal
	movq    $0, %rsi
	vxorpd  %ymm0, %ymm0
.Lzvec:
	vmovupd %ymm0, 0(%r12,%rsi)
	addq    $32, %rsi
	decq    %rax
	jnz     .Lzvec
.Lzero_scal:
	movq    %rdi, %rax
	movq    $4, %rdx
	divq    %rdx
	testq   %rdx, %rdx
	jz      .Lzero_end
	shlq    $5, %rax
	movsd   $0.0, %xmm1
.Lzscal:
	movsd   %xmm1, 0(%r12,%rax)
	addq    $8, %rax
	decq    %rdx
	jnz     .Lzscal
.Lzero_end:

	# Outer loop
	movq    $0, %rcx
	cmpq    %rsi, %rcx
	je      .Lend

.Louter:
	vxorpd  %xmm1, %xmm1        # q_acc = 0
	movsd   0(%r14,%rcx,8), %xmm5  # xmm5 = r[i]
	vpbroadcastsd %ymm4, %xmm5     # ymm4 = r[i] broadcast

	movq    %rcx, %rax
	mulq    %rdi, %rax
	leaq    0(%r15,%rax,8), %rdx   # rdx = &A[i*m]

	movq    %rdi, %rax
	shrq    $2, %rax
	jz      .Liscl
	movq    $0, %rsi
.Livec:
	vmovupd 0(%rdx,%rsi), %ymm2
	vmovupd 0(%r12,%rsi), %ymm0
	vmovupd 0(%r10,%rsi), %ymm3
	vmulpd  %ymm4, %ymm2, %ymm5
	vaddpd  %ymm0, %ymm5, %ymm5
	vmovupd %ymm5, 0(%r12,%rsi)
	vmulpd  %ymm2, %ymm3, %ymm7
	vextractf128 $1, %ymm7, %xmm8
	addpd   %xmm8, %xmm7
	vunpckhpd %xmm7, %xmm7, %xmm8
	vunpcklpd %xmm7, %xmm7, %xmm7
	addpd   %xmm8, %xmm7
	addsd   %xmm7, %xmm1
	addq    $32, %rsi
	decq    %rax
	jnz     .Livec
.Liscl:
	movq    %rdi, %rax
	movq    $4, %rdx
	divq    %rdx
	testq   %rdx, %rdx
	jz      .Lidone
	shlq    $5, %rax
.Liscll:
	movsd   0(%rdx,%rax), %xmm2
	movsd   0(%r12,%rax), %xmm0
	movsd   0(%r10,%rax), %xmm3
	mulsd   %xmm5, %xmm2      # xmm2 = r[i] * A
	addsd   %xmm2, %xmm0      # xmm0 = s + r*A
	movsd   %xmm0, 0(%r12,%rax)
	mulsd   %xmm2, %xmm3      # wait, xmm2 is now r*A, but we need A*p
	# Fix: reload A
	movsd   0(%rdx,%rax), %xmm2  # A
	movsd   0(%r10,%rax), %xmm3  # p
	mulsd   %xmm2, %xmm3      # A*p
	addsd   %xmm3, %xmm1      # q_acc += A*p
	addq    $8, %rax
	decq    %rdx
	jnz     .Liscll
.Lidone:
	movsd   %xmm1, 0(%r13,%rcx,8)
	incq    %rcx
	cmpq    %rsi, %rcx
	jne     .Louter
.Lend:
	vzeroupper
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	retq
	.size bicg, .-bicg
