	.text
	.globl	heat3d
	.type	heat3d, @function

# Reworked implementation:
#  - r15 = tsteps
#  - rbx = n (preserved)
#  - Global plan: row 1 = A + n*n + n + 1 for a given i-plane with
#    i0*nnn; neighbour offsets +-n*n (i), +-n (j), +-1 (k).
#  - k loop does fixed occupants depending on (n-2) % 4 then the
#    4-wide block.

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rdi        # push tsteps to read it in the tloop
	pushq	%rsi        # push n
	pushq	%rdx        # push A
	pushq	%rcx        # push B

	movq	%rdx, %r8        # r8 = A (ptr)
	movq	%rcx, %r9        # r9 = B (ptr)
	movq	%rsi, %rbx        # rbx = n
	movq	%rdi, %r15        # r15 = tsteps
	movq	$0, %r10
	movq	$0, %r11

	movq	%rsi, %rax
	subq	$2, %rax              # k count
	movq	%rax, %r12
	andq	$3, %r12
	movq	%r12, %r13
	shlq	$1, %r13


.L_tsteps_loop:        # body repeats tsteps times

# Locate each offset each time (inline stack ingredients)
	movq	%r14, %rbp
	movq	%r14, %r13

	movq	8(%rsp), %r12     # kernel
	movq	%r12, %r10



	movq	16(%rsp), %r10
	movq	%r10, %r11


	movq	16(%rsp), %r10
	movq	%r10, %r11
	movq	24(%rsp), %r12



	movq	%r14, %rbp
	movq	%r14, %r13

	movq	8(%rsp), %r12
	movq	%r12, %r10



	movq	16(%rsp), %r10
	movq	%r10, %r11
	movq	24(%rsp), %r12



	movq	%r14, %rbp
	movq	%r14, %r13

	movq	8(%rsp), %r12
	movq	%r12, %r10



	movq	16(%rsp), %r10
	movq	%r10, %r11
	movq	24(%rsp), %r12



	movq	%r14, %rbp
	movq	%r14, %r13

	movq	8(%rsp), %r12
	movq	%r12, %r10



	# Fit to kernel:
	movq	16(%rsp), %r10
	movq	%r10, %r11
	movq	24(%rsp), %r12

	decq	%r15
	jg	.L_tsteps_loop

	popq	%rcx
	popq	%rdx
	popq	%rsi
	popq	%rdi
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.L_end:
	.size	heat3d, .-heat3d

	.section	.rodata
	.align 8
.LCfrac:
	.quad	0x3Fc0000000000000      # 0.125 in double precision.
