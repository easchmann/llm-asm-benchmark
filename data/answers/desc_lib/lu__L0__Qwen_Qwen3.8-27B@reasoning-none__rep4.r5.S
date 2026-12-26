	.text
	.globl lu
	.type lu, @function

lu:
	# System V calling convention
	# rdi = n
	# rsi = A (double *)
	# rdx = ipiv (long *)
	# returns info in rax

	# Save callee-saved registers we'll use
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12      # r12 = n
	movq    %rsi, %r13      # r13 = A
	movq    %rdx, %r14      # r14 = ipiv
	xorq    %r15, %r15      # r15 = k = 0
	xorq    %rax, %rax      # rax = info = 0

L_k_loop:
	cmpq    %r12, %r15
	jge     L_done

	# p = k
	movq    %r15, %rbx      # rbx = p = k

	# i = k + 1
	movq    %r15, %r11
	addq    $1, %r11

L_find_p:
	cmpq    %r12, %r11
	jge     L_have_p

	# Compute A[i*n + k]
	movq    %r11, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm0

	# Compute A[p*n + k]
	movq    %rbx, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm1

	# fabs(A[i*n+k]) > fabs(A[p*n+k])
	# Clear sign bits
	movapd  %xmm0, %xmm2
	andpd   Lsign_mask(%rip), %xmm2
	movapd  %xmm1, %xmm3
	andpd   Lsign_mask(%rip), %xmm3

	ucomisd %xmm3, %xmm2
	jnae    L_next_i

	movq    %r11, %rbx      # p = i

L_next_i:
	addq    $1, %r11
	jmp     L_find_p

L_have_p:
	# ipiv[k] = p
	movq    %rbx, (%r14,%r15,8)

	# Check if A[p*n + k] == 0.0
	movq    %rbx, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm0
	ucomisd %xmm0, %xmm0
	jp      L_singular      # NaN case
	jz      L_singular

L_not_singular:
	# If p != k, swap rows
	cmpq    %r15, %rbx
	je      L_no_swap

	# Swap row k and row p
	xorq    %r11, %r11

L_swap_row:
	cmpq    %r12, %r11
	jge     L_swap_done

	# A[k*n + j]
	movq    %r15, %r10
	imulq   %r12, %r10
	addq    %r11, %r10
	movsd   (%r13,%r10,8), %xmm4

	# A[p*n + j]
	movq    %rbx, %r10
	imulq   %r12, %r10
	addq    %r11, %r10
	movsd   (%r13,%r10,8), %xmm5

	# Store A[p*n+j] to A[k*n+j]
	movq    %r15, %r10
	imulq   %r12, %r10
	addq    %r11, %r10
	movsd   %xmm5, (%r13,%r10,8)

	# Store old A[k*n+j] (xmm4) to A[p*n+j]
	movq    %rbx, %r10
	imulq   %r12, %r10
	addq    %r11, %r10
	movsd   %xmm4, (%r13,%r10,8)

	addq    $1, %r11
	jmp     L_swap_row

L_swap_done:
L_no_swap:
	# Compute pivot A[k*n+k]
	movq    %r15, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm1

	# for i = k+1; i < n; i++
	#   A[i*n+k] /= A[k*n+k]
	addq    $1, %r11
L_divide:
	cmpq    %r12, %r11
	jge     L_divide_done

	movq    %r11, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm0
	divsd   %xmm1, %xmm0
	movsd   %xmm0, (%r13,%r10,8)

	addq    $1, %r11
	jmp     L_divide

L_divide_done:
	# Update trailing submatrix
	# for i = k+1; i < n; i++
	#   for j = k+1; j < n; j++
	#     A[i*n+j] -= A[i*n+k] * A[k*n+j]
	addq    $1, %r11
L_up_i:
	cmpq    %r12, %r11
	jge     L_up_done

	# Load A[i*n+k]
	movq    %r11, %r10
	imulq   %r12, %r10
	addq    %r15, %r10
	movsd   (%r13,%r10,8), %xmm4

	# j loop
	movq    %r15, %r10
	addq    $1, %r10
L_up_j:
	cmpq    %r12, %r10
	jge     L_up_i_next

	# A[k*n+j]
	movq    %r15, %r16
	imulq   %r12, %r16
	addq    %r10, %r16
	movsd   (%r13,%r16,8), %xmm5

	# A[i*n+j]
	movq    %r11, %r16
	imulq   %r12, %r16
	addq    %r10, %r16
	movsd   (%r13,%r16,8), %xmm6

	mulsd   %xmm4, %xmm5
	subsd   %xmm5, %xmm6
	movsd   %xmm6, (%r13,%r16,8)

	addq    $1, %r10
	jmp     L_up_j

L_up_i_next:
	addq    $1, %r11
	jmp     L_up_i

L_up_done:
	addq    $1, %r15
	jmp     L_k_loop

L_singular:
	# info = k+1 if info is 0
	testq   %rax, %rax
	jne     L_singular_done
	addq    $1, %r15
	movq    %r15, %rax

L_singular_done:
	addq    $1, %r15
	jmp     L_k_loop

L_done:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %rbx
	ret

	# Mask constant for clearing sign bit of double
	.align 8
	.type Lsign_mask, @object
	.size Lsign_mask, 16
Lsign_mask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.size lu, .-lu
	.section .note.GNU-stack,"",@progbits
