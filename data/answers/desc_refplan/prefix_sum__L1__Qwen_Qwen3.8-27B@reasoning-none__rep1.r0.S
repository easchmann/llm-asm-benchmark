	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# rax = running sum
	# rcx = index i
	# We'll use rdi as n, rsi as a pointer, rdx as out pointer
	# Need to preserve rdi, rsi, rdx? They are caller-saved, so we can clobber them.
	# Let's use:
	# rdi = n
	# rsi = a
	# rdx = out
	# rax = running sum
	# rcx = index
	# We need to compute a[i] = *(rsi + 8*i) and store to out[i] = *(rdx + 8*i)
	
	# Initialize
	# rax = 0
	# rcx = 0
	# Loop while rcx < n
	
	mov $0, %rax        # running sum = 0
	mov $0, %rcx        # index = 0
	
.Lloop:
	cmp %rdi, %rcx      # compare rcx with n
	jge .Ldone          # if rcx >= n, done
	
	# Load a[rcx]
	mov (%rsi, %rcx, 8), %r8  # r8 = a[rcx]
	add %r8, %rax     # rax = rax + a[rcx]
	mov %rax, (%rdx, %rcx, 8) # out[rcx] = rax
	
	inc %rcx
	jmp .Lloop
	
.Ldone:
	ret
	
	.size prefix_sum, .-prefix_sum
