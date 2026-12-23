	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Step 1: Zero the hist array (assume at least 1 entry)
	xor eax, eax
	mov r8, rdx          # r8 = nbins (we'll use as loop counter for zeroing)
zero_loop:
	mov QWORD PTR [rcx + rax*8], 0
	inc rax
	cmp rax, r8
	jl zero_loop

	# Step 2: Process data using AVX2 if n >= 8
	mov r9, rsi          # r9 = current data pointer
	mov r10, rdi         # r10 = n
	cmp r10, 8
	jl scalar_tail

	# AVX2 loop for the bulk (8 at a time)
	# But note: each data element is a long (8 bytes), so 8 elements = 64 bytes.
	# We'll use ymm registers to load 8 longs, then scatter using gather? 
	# That would be heavy. Instead, we'll use scalar loads but unroll 8 times for speed.

	# Since random access is needed, AVX2 gather would need vector indices.
	# We'll use a simpler approach: process 8 at a time using scalar loads and increments.

	# Unrolled loop for groups of 8
	mov rax, 0            # index for the block of 8
block_loop:
	# Load 8 data elements (each 8 bytes) — they are at r9 + rax*8
	mov r11, QWORD PTR [r9 + rax*8]      # data[rax+0]
	mov rbx, QWORD PTR [r9 + rax*8 + 8]  # data[rax+1]
	mov r12, QWORD PTR [r9 + rax*8 +16]
	mov r13, QWORD PTR [r9 + rax*8 +24]
	mov r14, QWORD PTR [r9 + rax*8 +32]
	mov r15, QWORD PTR [r9 + rax*8 +40]
	mov rbp, QWORD PTR [r9 + rax*8 +48]
	mov r8,  QWORD PTR [r9 + rax*8 +56]

	# Increment hist[these]
	inc QWORD PTR [rcx + r11*8]
	inc QWORD PTR [rcx + rbx*8]
	inc QWORD PTR [rcx + r12*8]
	inc QWORD PTR [rcx + r13*8]
	inc QWORD PTR [rcx + r14*8]
	inc QWORD PTR [rcx + r15*8]
	inc QWORD PTR [rcx + rbp*8]
	inc QWORD PTR [rcx + r8*8]

	add rax, 8
	cmp rax, r10
	jle block_loop       # careful: we want to process while rax <= n-8

	# Now handle the tail (0 to 7 elements)
	mov r11, r10
	sub r11, rax          # remaining count = n - rax
	test r11, r11
	jz done

	# scalar tail loop
	mov r12, rax          # start index
scalar_tail:
	mov r13, QWORD PTR [r9 + r12*8]   # data[r12]
	inc QWORD PTR [rcx + r13*8]
	inc r12
	dec r11
	jnz scalar_tail

done:
	ret

	.size histogram, .-histogram
