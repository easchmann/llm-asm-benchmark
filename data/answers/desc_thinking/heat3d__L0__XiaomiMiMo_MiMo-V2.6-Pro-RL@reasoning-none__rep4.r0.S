	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	// Prologue
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	subq	$88, %rsp

	// Save arguments
	// rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq	%rdi, -0x18(%rsp) // tsteps
	movq	%rsi, %r12       // n
	movq	%rdx, %r14       // A
	movq	%rcx, %r15       // B

	// Constants
	movabs	$0x3fc0000000000000, %rax // 0.125
	movq	%rax, -0x48(%rsp)
	movabs	$0x3fd0000000000000, %rax // 0.25
	movq	%rax, -0x50(%rsp)

	// Strides (bytes)
	// n -> n_8
	// n^2 -> n2_8
	movq	%rsi, %rax
	salq	$3, %rax           // n_8
	movq	%rax, -0x28(%rsp)  // store n_8
	imulq	%rsi, %rax         // n_8 * n = n2_8
	movq	%rax, -0x38(%rsp)  // store n2_8

	// Loop limit: n-1
	leaq	-1(%rsi), %rsi
	movq	%rsi, -0x40(%rsp)  // store n-1

	// i counter init
	movq	$1, %r13
	movq	-0x18(%rsp), %rax // tsteps
	testq	%rax, %rax
	jle	.Ldone

.Ltime_loop:
	// Save tsteps
	movq	%rax, -0x18(%rsp)

	// Loop 1: B = f(A)
	// r13 = i
	jmp	.Li_check_1

.Li_loop_1:
	movq	$1, %r8 // j
.Lj_loop_1:
	movq	$1, %r9 // k
.Lk_loop_1:
	// Calculate base offset
	// idx = (i*n + j)*n + k
	movq	%r13, %rax
	imulq	%r12, %rax // i*n
	addq	%r8, %rax   // + j
	imulq	%r12, %rax // * n
	addq	%r9, %rax   // + k
	salq	$3, %rax    // * 8 (offset in bytes)

	// Load Strides
	movq	-0x28(%rsp), %r10 // n_8
	movq	-0x38(%rsp), %r11 // n2_8

	// Pointers to A
	leaq	(%r14, %rax), %rbx // Center

	// Load Center
	vmovsd	(%rbx), %xmm15

	// Load k neighbors
	// k+1
	addq	$8, %rbx
	vmovsd	(%rbx), %xmm3
	// k-1
	subq	$16, %rbx
	vmovsd	(%rbx), %xmm4
	// Reset
	addq	$8, %rbx

	// j neighbors
	addq	%r10, %rbx
	vmovsd	(%rbx), %xmm5
	subq	%r10, %rbx
	subq	%r10, %rbx
	vmovsd	(%rbx), %xmm6
	addq	%r10, %rbx

	// i neighbors
	addq	%r11, %rbx
	vmovsd	(%rbx), %xmm7
	subq	%r11, %rbx
	subq	%r11, %rbx
	vmovsd	(%rbx), %xmm8

	// Compute
	vaddsd	%xmm3, %xmm4, %xmm9   // dz
	vaddsd	%xmm5, %xmm6, %xmm10  // dy
	vaddsd	%xmm7, %xmm8, %xmm11  // dx

	vaddsd	%xmm10, %xmm9, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm13 // Sum of neighbors

	movsd	-0x48(%rsp), %xmm1 // 0.125
	vmulsd	%xmm1, %xmm13, %xmm14 // 0.125 * Sum

	movsd	-0x50(%rsp), %xmm1 // 0.25
	vfmadd132sd %xmm15, %xmm14, %xmm1 // 0.25 * center + 0.125 * Sum

	// Store to B
	lea	(%r15, %rax), %rbx
	vmovsd	%xmm1, (%rbx)

	// Loop k
	addq	$1, %r9
	cmpq	-0x40(%rsp), %r9
	jl	.Lk_loop_1

	// Loop j
	addq	$1, %r8
	cmpq	-0x40(%rsp), %r8
	jl	.Lj_loop_1

	// Loop i
	addq	$1, %r13
.Li_check_1:
	cmpq	-0x40(%rsp), %r13
	jl	.Li_loop_1

	// Loop 2: A = f(B)
	// Reset i
	movq	$1, %r13
	jmp	.Li_check_2

.Li_loop_2:
	movq	$1, %r8 // j
.Lj_loop_2:
	movq	$1, %r9 // k
.Lk_loop_2:
	// Calculate base offset
	movq	%r13, %rax
	imulq	%r12, %rax
	addq	%r8, %rax
	imulq	%r12, %rax
	addq	%r9, %rax
	salq	$3, %rax

	// Load Strides
	movq	-0x28(%rsp), %r10
	movq	-0x38(%rsp), %r11

	// Pointers to B (Source)
	lea	(%r15, %rax), %rbx

	// Load Center
	vmovsd	(%rbx), %xmm15

	// Load k neighbors
	addq	$8, %rbx
	vmovsd	(%rbx), %xmm3
	subq	$16, %rbx
	vmovsd	(%rbx), %xmm4
	addq	$8, %rbx

	// j neighbors
	addq	%r10, %rbx
	vmovsd	(%rbx), %xmm5
	subq	%r10, %rbx
	subq	%r10, %rbx
	vmovsd	(%rbx), %xmm6
	addq	%r10, %rbx

	// i neighbors
	addq	%r11, %rbx
	vmovsd	(%rbx), %xmm7
	subq	%r11, %rbx
	subq	%r11, %rbx
	vmovsd	(%rbx), %xmm8

	// Compute
	vaddsd	%xmm3, %xmm4, %xmm9
	vaddsd	%xmm5, %xmm6, %xmm10
	vaddsd	%xmm7, %xmm8, %xmm11

	vaddsd	%xmm10, %xmm9, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm13

	movsd	-0x48(%rsp), %xmm1
	vmulsd	%xmm1, %xmm13, %xmm14

	movsd	-0x50(%rsp), %xmm1
	vfmadd132sd %xmm15, %xmm14, %xmm1

	// Store to A
	lea	(%r14, %rax), %rbx
	vmovsd	%xmm1, (%rbx)

	// Loop k
	addq	$1, %r9
	cmpq	-0x40(%rsp), %r9
	jl	.Lk_loop_2

	// Loop j
	addq	$1, %r8
	cmpq	-0x40(%rsp), %r8
	jl	.Lj_loop_2

	// Loop i
	addq	$1, %r13
.Li_check_2:
	cmpq	-0x40(%rsp), %r13
	jl	.Li_loop_2

	// Loop back
	movq	-0x18(%rsp), %rax
	decq	%rax
	jg	.Ltime_loop

.Ldone:
	addq	$88, %rsp
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
