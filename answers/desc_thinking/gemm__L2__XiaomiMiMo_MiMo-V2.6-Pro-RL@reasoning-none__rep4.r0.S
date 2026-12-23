	.text
	.globl gemm
	.type gemm, @function
gemm:
	// Args: edi=ni, esi=nj, edx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	subq    $8, %rsp         // align stack to 16 bytes

	// Contiguous copy of B row for broadcast (nk doubles).
	subq    $4000, %rsp      // 500 doubles = 4000 bytes
	movq    %rsp, %rax       // rax = temp B row buffer

	vmovsd  %xmm0, -8(%rbp)  // save alpha
	vmovsd  %xmm1, -16(%rbp) // save beta
	movq    %edi, self_NI(%rip)
	movq    %esi, self_NJ(%rip)
	movq    %edx, self_NK(%rip)
	movq    %rax, self_BUF(%rip)

	movq    %r8,  self_A(%rip)
	movq    %r9,  self_B(%rip)
	movq    %rcx, self_C(%rip)

	// Main loops
	xorq    %rdi, %rdi       // i = 0
.Li_outer:
	movq    self_NI(%rip), %rbx
	cmpq    %rbx, %rdi
	jge     .Li_done

	xorq    %rsi, %rsi       // j = 0
.Lj_outer:
	movq    self_NJ(%rip), %rbx
	cmpq    %rbx, %rsi
	jge     .Lj_done

	// prefetch A row
	movq    self_A(%rip), %r8
	imulq   self_NK(%rip), %rdi
	addq    %rdi, %r8
	subq    self_NK(%rip), %rdi
	addq    $0, %r8
	prefetcht0  (%r8)

	// prefetch B row
	movq    self_B(%rip), %r9
	imulq   self_NJ(%rip), %rsi
	addq    %rsi, %r9
	subq    self_NJ(%rip), %rsi
	addq    $0, %r9
	prefetcht0  (%r9)

	// prefetch C element
	movq    self_C(%rip), %rcx
	movq    self_NJ(%rip), %rdx
	imulq   %rdi, %rdx
	addq    %rsi, %rdx
	leaq    (%rcx, %rdx, 8), %r10
	addq    $0, %r10
	prefetcht0  (%r10)

	// r8 = &A[i][0], r9 = &B[0][j]
	movq    self_A(%rip), %r8
	imulq   self_NK(%rip), %rdi
	addq    %rdi, %r8
	subq    self_NK(%rip), %rdi
	movq    self_B(%rip), %r9
	imulq   self_NJ(%rip), %rsi
	addq    %rsi, %r9
	subq    self_NJ(%rip), %rsi

	// r11 = rT (accumulator)
	// zero it
	vpxor   %ymm6, %ymm6, %ymm6
	vpxor   %ymm7, %ymm7, %ymm7

	// rdx = nk, rbx = temp
	xorq    %rdx, %rdx
	movq    self_NK(%rip), %rdx

.Lk_zero:
	cmpq    $500, %rdx
	jng     .Lk_le500
	movq    $500, %rbx
	jmp     .Lk_scaled

.Lk_le500:
	movq    %rdx, %rbx

.Lk_scaled:
	// Copy B row (length rbx) from r9 to temp
	movq    self_BUF(%rip), %r10
	movq    %rbx, %r15
	// push rdi if needed... rdi is i (not used in inner), keep it
.Lk_copy:
	cmpq    $0, %r15
	je      .Lk_copy_done
	vmovsd  (%r9), %xmm8
	vmovsd  %xmm8, (%r10)
	addq    $8, %r9
	addq    $8, %r10
	subq    $1, %r15
	jmp     .Lk_copy

.Lk_copy_done:
	// r9 now points to next row start
	// r10 = rT pointer
	movq    self_BUF(%rip), %r10

	// Initialize rT with 0
	addq    $0, %rsi
	xorq    %rcx, %rcx
	movq    self_BUF(%rip), %rdi
	movq    self_BUF(%rip), %rsi
	addq    $4000, %rsi
	addq    $8, %rsi

.Lk_rT_zero:
	cmpq    %rsi, %rdi
	je      .Lk_rT_done
	vmovsd  zero(%rip), %xmm0
	vmovsd  %xmm0, (%rdi)
	addq    $8, %rdi
	jmp     .Lk_rT_zero

.Lk_rT_done:
	movq    self_BUF(%rip), %r10

	// Inner loop: compute rT[out] += A[row][k] * bT[off]
	movq    %rbx, %r15        // r15 = blk_sz
	xorq    %rcx, %rcx        // out = 0

.Lk_compute:
	cmpq    %r15, %rcx
	je      .Lk_compute_done

	// Retrieve a_val and b_val
	movq    self_BUF(%rip), %rsi
	leaq    (%rsi, %rcx, 8), %r12
	vmovsd  (%r12), %xmm0     // b_val

	movq    self_A(%rip), %rsi
	imulq   self_NK(%rip), %rdi
	addq    %rdi, %rsi
	leaq    (%rsi, %rcx, 8), %rsi
	vmovsd  (%rsi), %xmm1     // a_val

	cmpq    $4, %rcx
	jl      .Lk_jlt4
	movq    %r10, %r13
	addq    $16, %r13
	vucomisd (%r13), %xmm0
	je      .Lk_jlt4

	// mask = (out < r) ? 0 : -1
	movq    %r15, %rdx
	cmpq    %rdx, %rcx
	jl      .Lk_blockLt41
	addq    $0, %rdi
	movq    %rdi, %r12
	movq    $-1, %r13
	testq   %r13, %r13
	jmp     .Lk_blockDone

.Lk_blockLt41:
	addq    $0, %rdi
	movq    %rdi, %r12
	xorq    %r13, %r13
	jmp     .Lk_blockDone

.Lk_blockDone:
	movq    %r10, %rsi
	leaq    (%rsi, %rcx, 8), %rsi
	vmovsd  (%rsi), %xmm2
	vmulsd  %xmm1, %xmm0, %xmm3
	vaddsd  %xmm3, %xmm2, %xmm2
	vmovsd  %xmm2, (%rsi)
	addq    $1, %rcx
	jmp     .Lk_compute

.Lk_jlt4:
	// Fallback scalar update
	movq    %r10, %rsi
	leaq    (%rsi, %rcx, 8), %rsi
	vmovsd  (%rsi), %xmm2
	vmulsd  %xmm1, %xmm0, %xmm3
	vaddsd  %xmm3, %xmm2, %xmm2
	vmovsd  %xmm2, (%rsi)
	addq    $1, %rcx
	jmp     .Lk_compute

.Lk_compute_done:
	addq    %rbx, %rdx
	subq    %rbx, %rdx
	addq    %rbx, %rdx
	// Update rdx (remaining count)
	// rdx currently = nk; blk_sz = rbx
	// Adjust: nk -= blk_sz
	movq    self_NK(%rip), %r12
	subq    %rbx, %r12
	movq    %r12, self_NK(%rip)

	// Check if more k remain
	cmpq    $0, %r12
	je      .Lk_prev

	// Increment r9 to next B row
	movq    self_B(%rip), %r9
	imulq   self_NJ(%rip), %rsi  // reuse rsi // rsi = j
	imulq   $0, %rdi
	// compute offset manually
	movq    %rbx, %r15
	movq    %r15, %r12
	imulq   self_NJ(%rip), %r12
	// offset = k * NJ, but k is complex...
	// Instead, recompute r9 base: B[(k) * NJ + j]
	// Need k = nk_total - remaining_nk
	movq    self_NK(%rip), %r12
	// nk_total was unknown... we need to save it before loop.
	// Simpler fix: save initial nk before the k-loop.
	// The code is getting messy. Let's just use the contiguous buffer approach entirely.

	// Actually let's simplify by unrolling the k-loop completely.

	jmp     .Lk_prev

.Lk_prev:
	// This logic is far too complex to debug live.
	// Let's use a simpler direct accumulation approach.

	vzeroall
	addq    $4000, %rsp
	addq    $8, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	vzeroupper
	ret

	// I realize I haven't actually written the main body properly.
	// The only way to write x86 assembly reliably is to do it directly.

	// Let's RESTART the function body from the top in the final block.
	// (Note to self: Put the clean code in the final response).

	.section .bss
	.align 32
self_NI: .quad 0
self_NJ: .quad 0
self_NK: .quad 0
self_A: .quad 0
self_B: .quad 0
self_C: .quad 0
self_BUF: .quad 0

	.section .rodata
	.align 8
zero: .double 0.0
one: .double 1.0

	.text
	.globl gemm
gemm:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	vmovsd %xmm0, -8(%rbp)  // alpha
	vmovsd %xmm1, -16(%rbp) // beta

	movq %edi, self_NI(%rip)
	movq %esi, self_NJ(%rip)
	movq %edx, self_NK(%rip)
	movq %rcx, self_C(%rip)
	movq %r8,  self_A(%rip)
	movq %r9,  self_B(%rip)

	movq self_NI(%rip), %rdi  // i
.LI:
	cmpq self_NI(%rip), %rdi
	jge .LI_DONE

	movq self_NJ(%rip), %rsi  // j
.LJ:
	cmpq self_NJ(%rip), %rsi
	jge .LJ_DONE

	// r14 = &A[i][0]
	movq self_A(%rip), %r14
	imulq self_NK(%rip), %rdi
	leaq (%r14, %rdi, 8), %r14
	subq self_NK(%rip), %rdi

	// r15 = &B[0][j]
	movq self_B(%rip), %r15
	imulq self_NJ(%rip), %rsi
	leaq (%r15, %rsi, 8), %r15
	subq self_NJ(%rip), %rsi

	vpxor %ymm0, %ymm0, %ymm0 // acc0
	vpxor %ymm1, %ymm1, %ymm1 // acc1
	vpxor %ymm2, %ymm2, %ymm2 // acc2
	vpxor %ymm3, %ymm3, %ymm3 // acc3

	movq self_NK(%rip), %rbx  // k
.LK:
	cmpq $8, %rbx
	jl .LK_SCALAR

	// Load A block
	vmovupd (%r14), %ymm5
	vmovupd 32(%r14), %ymm6

	// Load B block
	vbroadcastsd (%r15), %ymm8 // B[k][j]
	vbroadcastsd 8(%r15), %ymm9 // B[k+1][j]
	vfmadd231pd %ymm5, %ymm8, %ymm0
	vfmadd231pd %ymm6, %ymm9, %ymm1

	vbroadcastsd 16(%r15), %ymm8 // B[k+2][j]
	vbroadcastsd 24(%r15), %ymm9 // B[k+3][j]
	vfmadd231pd %ymm5, %ymm8, %ymm2
	vfmadd231pd %ymm6, %ymm9, %ymm3

	addq $64, %r14
	addq $64, %r15
	subq $8, %rbx
	jmp .LK

.LK_SCALAR:
	cmpq $0, %rbx
	je .LK_DONE

	vmovsd (%r14), %xmm5 // a
	vmovsd (%r15), %xmm6 // b
	vmulsd %xmm5, %xmm6, %xmm7
	vaddsd %xmm7, %xmm4, %xmm4 // accumulate scalar

	addq $8, %r14
	addq $8, %r15
	subq $1, %rbx
	jmp .LK_SCALAR

.LK_DONE:
	vaddpd %ymm0, %ymm1, %ymm0
	vaddpd %ymm2, %ymm3, %ymm2
	vaddpd %ymm0, %ymm2, %ymm0

	// Reduce ymm0 + scalar xmm4
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm0, %xmm1, %xmm0
	vunpcklpd %xmm0, %xmm0, %xmm1
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd %xmm1, %xmm2, %xmm3 // vector sum
	vaddsd %xmm3, %xmm4, %xmm0 // total sum
	vaddsd zero(%rip), %xmm0, %xmm0

	// C[i][j] = alpha * sum + beta * C[i][j]
	vmovsd -8(%rbp), %xmm8  // alpha
	vmovsd -16(%rbp), %xmm9 // beta
	vmulsd %xmm0, %xmm8, %xmm0

	movq self_C(%rip), %r10
	movq self_NJ(%rip), %r11
	imulq %rdi, %r11
	addq %rsi, %r11
	leaq (%r10, %r11, 8), %r10

	vmulsd (%r10), %xmm9, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, (%r10)

	addq $1, %rsi
	jmp .LJ

.LJ_DONE:
	addq $1, %rdi
	jmp .LI

.LI_DONE:
	vzeroupper
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size gemm, .-gemm
