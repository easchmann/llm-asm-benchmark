	.text
	.globl  atax
	.type   atax, @function
atax:
	// rdi = m, rsi = n, rdx = A, rcx = x, r8  = y, r9  = tmp
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	subq    $8, %rsp          // total extra = 56 bytes; keeps RSP 16-aligned

	movq    %rcx, %r12        // x
	movq    %r8,  %r13        // y
	movq    %r9,  %r14        // tmp
	movq    %rdx, %r15        // A

	// =============== Step 1: tmp = A * x ===============
	xorq    %r10, %r10        // i = 0

.Lrow:
	cmpq    %rdi, %r10
	jge     .Lstep2

	// row pointer = A + i*n*8  (i in r10)
	movq    %r10, %rcx
	imulq   %rsi, %rcx        // rcx = i*n
	leaq    (%r15, %rcx, 8), %rcx    // rcx = &A[i][0]

	xorpd   %xmm0, %xmm0     // scalar accumulator = 0

	movq    %rsi, %r11
	andq    $-4, %r11         // number of elements handled by vector loop
	xorq    %rbx, %rbx        // j = 0
	vpxor   %ymm2, %ymm2, %ymm2

	cmpq    %r11, %rbx
	jae     .Ltail_i

.Lvec_i:
	vmovupd (%rcx, %rbx, 8), %ymm4
	vmovupd (%r12, %rbx, 8), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm3
	vaddpd  %ymm2, %ymm3, %ymm2
	addq    $4, %rbx
	cmpq    %r11, %rbx
	jb      .Lvec_i

	// horizontal reduce ymm2 -> xmm0
	vextractf128 $1, %ymm2, %xmm1
	vaddpd  %xmm2, %xmm1, %xmm1   // 128-bit add of low + high lanes
	vhaddpd %xmm1, %xmm1, %xmm0   // both lanes get total sum -> low 64 bits is sum

.Ltail_i:
	cmpq    %rsi, %rbx
	jge     .Lstore_i

.Ltail_i_loop:
	movsd   (%rcx, %rbx, 8), %xmm1
	mulsd   (%r12, %rbx, 8), %xmm1
	addsd   %xmm1, %xmm0
	incq    %rbx
	cmpq    %rsi, %rbx
	jl      .Ltail_i_loop

.Lstore_i:
	movsd   %xmm0, (%r14, %r10, 8)
	incq    %r10
	jmp     .Lrow

.Lstep2:
	// ============ Zero y[0 .. n-1] ============
	xorq    %rbx, %rbx
	movq    %rsi, %r11
	andq    $-4, %r11
	vpxor   %ymm0, %ymm0, %ymm0

.Lzero_vec:
	cmpq    %r11, %rbx
	jae     .Lzero_tail
	vmovupd %ymm0, (%r13, %rbx, 8)
	addq    $4, %rbx
	jmp     .Lzero_vec

.Lzero_tail:
	cmpq    %rsi, %rbx
	jge     .Lstep3
	movq    $0, (%r13, %rbx, 8)
	incq    %rbx
	jmp     .Lzero_tail

.Lstep3:
	// ============ Step 2: y += A^T * tmp ============
	xorq    %r10, %r10        // i = 0

.Lrow2:
	cmpq    %rdi, %r10
	jge     .Ldone

	// row pointer = A + i*n*8
	movq    %r10, %rcx
	imulq   %rsi, %rcx
	leaq    (%r15, %rcx, 8), %rcx

	// tmp[i] -> scalar (xmm6) and broadcast (ymm5)
	movsd   (%r14, %r10, 8), %xmm6
	vbroadcastsd %xmm6, %ymm5       // all 4 lanes = tmp[i]

	movq    %rsi, %r11
	andq    $-4, %r11
	xorq    %rbx, %rbx

	cmpq    %r11, %rbx
	jae     .Ltail_k

.Lvec_k:
	vmovupd (%r13, %rbx, 8), %ymm0
	vmovupd (%rcx,  %rbx, 8), %ymm2
	vmulpd  %ymm2, %ymm5, %ymm3
	vaddpd  %ymm0, %ymm3, %ymm0
	vmovupd %ymm0, (%r13, %rbx, 8)
	addq    $4, %rbx
	cmpq    %r11, %rbx
	jb      .Lvec_k

.Ltail_k:
	cmpq    %rsi, %rbx
	jge     .Lnext_k

.Ltail_k_loop:
	movsd   (%rcx, %rbx, 8), %xmm7   // A[i,j]
	mulsd   %xmm6, %xmm7             // A[i,j] * tmp[i]
	addsd   (%r13, %rbx, 8), %xmm7   // + y[j]  <-- FIXED
	movsd   %xmm7, (%r13, %rbx, 8)
	incq    %rbx
	cmpq    %rsi, %rbx
	jl      .Ltail_k_loop

.Lnext_k:
	incq    %r10
	jmp     .Lrow2

.Ldone:
	vzeroupper
	addq    $8, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
