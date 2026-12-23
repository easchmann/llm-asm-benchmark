	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Step 1: Zero the hist array
	xor eax, eax
	mov r8, rdx          # r8 = nbins
zero_loop:
	movq $0, (%rcx,%rax,8)
	inc rax
	cmp rax, r8
	jl zero_loop

	# Step 2: Process data
	mov r9, rsi          # r9 = data pointer
	mov r10, rdi         # r10 = n
	xor r11, r11         # r11 = index

	# Main loop, process one at a time (simple, correct)
main_loop:
	cmp r11, r10
	jge done
	mov r12, (%r9,%r11,8)   # load data[i]
	addq $1, (%rcx,%r12,8)  # hist[data[i]]++
	inc r11
	jmp main_loop

done:
	ret

	.size histogram, .-histogram
