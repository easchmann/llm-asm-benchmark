	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments (System V AMD64 ABI):
	#   %rdi = n
	#   %rsi = a (const long *)
	#   %rdx = out (long *)
	#
	# Local:
	#   %rax = running sum s
	#   %rcx = index i
	#   %r8  = temporary

	xorq  %rax, %rax        # s = 0
	xorq  %rcx, %rcx        # i = 0

.loop:
	cmplq %rcx, %rdi       # compare i with n: computes rdi - rcx
	jge   .done            # if i >= n, exit loop

	# Load a[i]
	movq  (%rsi, %rcx, 8), %r8

	# s += a[i]
	addq  %r8, %rax

	# out[i] = s
	movq  %rax, (%rdx, %rcx, 8)

	# i++
	incl  %rcx

	jmp   .loop

.done:
	ret
