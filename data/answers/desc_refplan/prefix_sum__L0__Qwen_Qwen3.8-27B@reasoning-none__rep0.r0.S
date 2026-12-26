	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments:
	#   rdi = n
	#   rsi = a (const long *)
	#   rdx = out (long *)

	# Save rsi and rdx? They are caller-saved, so we can clobber them.
	# But we need to preserve the pointers for the loop.
	# Let's use:
	#   rdi = n
	#   rsi = a
	#   rdx = out
	#   rax = running sum
	#   rcx = index i

	xor rax, rax          # rax = 0 (running sum)
	xor rcx, rcx          # rcx = 0 (index i)

.loop:
	cmp rcx, rdi
	jge .done             # if i >= n, exit

	# Load a[i]
	mov r8, [rsi + rcx*8]

	# rax += a[i]
	add rax, r8

	# Store out[i] = rax
	mov [rdx + rcx*8], rax

	# i++
	inc rcx

	jmp .loop

.done:
	ret
