	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments:
	# rdi: n
	# rsi: x1
	# rdx: x2
	# rcx: y_1
	# r8:  y_2
	# r9:  A

	# Save caller-saved registers we'll use, and set up stack
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save n in r14 (callee-saved, so we saved it above)
	movq    %rdi, %r14

	# r12: A row pointer
	movq    %r9, %r12

	# r13: i counter (current row index)
	movq    $0, %r13

.Louter:
	cmpq    %r14, %r13
	jge     .Ldone

	# Load initial values
	movapd  (%rsi), %xmm0
	movapd  (%rdx), %xmm1

	# === x1[i] += sum_j A[i][j] * y_1[j] ===
	# Vectorized over j, 2 at a time
	movq    $0, %r10
.Lx1_loop:
	cmpq    %r14, %r10
	jge     .Lx1_done
	# Check if we can process 2 elements
	leaq    2(%r10), %r11
	cmpq    %r14, %r11
	jge     .Lx1_tail
	movapd  (%r12, %r10, 8), %xmm2
	movapd  (%rcx, %r10, 8), %xmm3
	mulpd   %xmm3, %xmm2
	addpd   %xmm2, %xmm0
	addq    $2, %r10
	jmp     .Lx1_loop
.Lx1_tail:
	movsd   (%r12, %r10, 8), %xmm2
	movsd   (%rcx, %r10, 8), %xmm3
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm0
.Lx1_done:
	movapd  %xmm0, (%rsi)

	# === x2[i] += sum_j A[j][i] * y_2[j] ===
	# Scalar loop, A[j][i] at A + (j*n + i)*8
	movq    $0, %r10
.Lx2_loop:
	cmpq    %r14, %r10
	jge     .Lx2_done
	# Compute A + (r10 * r14 + r13) * 8
	movq    %r10, %r11
	imulq   %r14, %r11
	addq    %r13, %r11
	leaq    (%r9, %r11, 8), %r15
	movsd   (%r15), %xmm2
	movsd   (%r8, %r10, 8), %xmm3
	mulsd   %xmm3, %xmm2
	addsd   %xmm2, %xmm1
	addq    $1, %r10
	jmp     .Lx2_loop
.Lx2_done:
	movapd  %xmm1, (%rdx)

	# Advance pointers
	addq    $8, %rsi
	addq    $8, %rdx
	addq    $8, %rcx
	addq    $8, %r8
	addq    $1, %r13
	# r12 += n*8
	movq    %r14, %r11
	imulq   $8, %r11
	addq    %r11, %r12

	jmp     .Louter

.Ldone:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	ret
