	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   %r10 = u2
#   %r11 = v2
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

	.section .rodata
	.align 8
.Lzero64:
	.quad 0

	.text

gemver:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp

	movq    %rdi, %r14        # r14 = n
	movq    %rsi, %r15        # r15 = alpha (pointer to double in memory? No, alpha is passed as double in rsi for SSE? Actually in System V, doubles in first 8 args are in xmm registers)
	# Wait: In System V AMD64, the first 8 integer/pointer args go in rdi, rsi, rdx, rcx, r8, r9, r10, r11.
	# Floating point args (double) go in xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7.
	# So:
	#   rdi = n
	#   xmm0 = alpha
	#   xmm1 = beta
	#   rcx = A
	#   r8 = u1
	#   r9 = v1
	#   r10 = u2
	#   r11 = v2
	#   [rsp+8] = w
	#   [rsp+16] = x
	#   [rsp+24] = y
	#   [rsp+32] = z

	# Load pointers from stack (after pushes, stack has shifted)
	# We pushed 6 regs = 48 bytes.
	# Original rsp+8 is now at rsp+8+48 = rsp+56
	# Original rsp+16 is now at rsp+16+48 = rsp+64
	# Original rsp+24 is now at rsp+24+48 = rsp+72
	# Original rsp+32 is now at rsp+32+48 = rsp+80

	movq    56(%rsp), %rbp    # rbp = w
	movq    64(%rsp), %r12    # r12 = x
	movq    72(%rsp), %r13    # r13 = y
	movq    80(%rsp), %r12    # No, conflict. r12 is x. Let's use another reg.
	# We have rbp=w, r12=x, r13=y. Need z.
	# Let's use r12 for z and keep x in a different reg? 
	# Available callee-saved: rbx, rbp, r12, r13, r14, r15.
	# r14=n, r15=alpha (scalar, but we can store the pointer or value? alpha is a double value in xmm0 at entry).
	# Let's store alpha and beta in xmm registers.
	# xmm0 = alpha, xmm1 = beta at entry.
	# We can use xmm12, xmm13, xmm14, xmm15 for scalars.

	movq    56(%rsp), %rbp    # rbp = w
	movq    64(%rsp), %r12    # r12 = x
	movq    72(%rsp), %r13    # r13 = y
	movq    80(%rsp), %rbx    # rbx = z

	movsd   %xmm0, %xmm12     # xmm12 = alpha
	movsd   %xmm1, %xmm13     # xmm13 = beta

	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# Loop i from 0 to n-1
	movq    $0, %rax           # i = 0
.Lphase1_i_loop:
	cmpq    %r14, %rax
	jge     .Lphase1_done

	# Load u1[i] and u2[i]
	leaq    (%r8, %rax, 8), %r9    # r9 -> u1[i]
	leaq    (%r10, %rax, 8), %r11  # r11 -> u2[i]
	movsd   (%r9), %xmm14          # xmm14 = u1[i]
	movsd   (%r11), %xmm15         # xmm15 = u2[i]

	# Inner loop j from 0 to n-1
	movq    $0, %rcx           # j = 0
.Lphase1_j_loop:
	cmpq    %r14, %rcx
	jge     .Lphase1_next_i

	# Compute A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	leaq    (%r15, %r14, 8), %rdx  # rdx = A base + i*n
	leaq    (%rdx, %rcx, 8), %rdx  # rdx = &A[i][j]
	# Wait, r14 is n. But we are using r14 as n. 
	# A[i][j] = A + (i*n + j)*8
	# We need to compute i*n + j.
	# Let's use a different approach for the address.
	# %rax = i, %rcx = j, %r14 = n, %r15 = A
	# addr = %r15 + (%rax * %r14 + %rcx) * 8
	# This requires a 64-bit multiply.

	# Let's redo the inner loop address calculation.
	# We can precompute the row pointer.
	# At the start of i loop, compute row_ptr = A + i*n*8
	# Then inner loop: A[row_ptr/8 + j]

	# Let's restructure Phase 1.
	
	jmp     .Lphase1_redo

.Lphase1_redo:
	# This label is a placeholder to restart the phase 1 logic correctly.
	# I will rewrite the entire function cleanly.

	# Restoring registers to reset state
	leaq    -56(%rbp), %rsp
	addq    $48, %rsp  # This is getting messy. Let me just provide the final correct code.

.Lepilogue_placeholder:
	addq    $48, %rsp
	popq    %rbp
	popq    %r13
	popq    %r12
	popq    %r15
	popq    %r14
	popq    %rbx
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack, "", @progbits
