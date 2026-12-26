	.text
	.globl sort8
	.type sort8, @function
sort8:
	# rdi = n, rsi = a
	# Convert n to number of groups: groups = n >> 3
	shr rdi, 3
	# rdi is now number of groups
	jmp .check_groups

.group_loop:
	# rsi points to current group of 8 longs
	# Perform insertion sort on 8 elements: a[0]..a[7]
	# Element 0 is already "sorted"
	# For i = 1..7:
	#   key = a[i]
	#   j = i - 1
	#   while j >= 0 and a[j] > key:
	#       a[j+1] = a[j]
	#       j--
	#   a[j+1] = key

	# i = 1
	mov rax, QWORD PTR [rsi + 8]   # key = a[1]
	mov rdx, 0                      # j = 0
	# Check a[0] > key (signed)
	cmp QWORD PTR [rsi], rax
	jle .done_i1
	mov QWORD PTR [rsi + 8], QWORD PTR [rsi]  # a[1] = a[0]
	mov QWORD PTR [rsi], rax                   # a[0] = key
	jmp .i2
.done_i1:
	mov QWORD PTR [rsi + 8], rax   # a[1] = key (already there, but keep consistent)

.i2:
	# i = 2
	mov rax, QWORD PTR [rsi + 16]  # key = a[2]
	mov rdx, 1                      # j = 1
.i2_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i2_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i2_done
	jmp .i2_loop
.i2_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# i = 3
	mov rax, QWORD PTR [rsi + 24]  # key = a[3]
	mov rdx, 2                      # j = 2
.i3_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i3_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i3_done
	jmp .i3_loop
.i3_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# i = 4
	mov rax, QWORD PTR [rsi + 32]  # key = a[4]
	mov rdx, 3                      # j = 3
.i4_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i4_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i4_done
	jmp .i4_loop
.i4_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# i = 5
	mov rax, QWORD PTR [rsi + 40]  # key = a[5]
	mov rdx, 4                      # j = 4
.i5_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i5_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i5_done
	jmp .i5_loop
.i5_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# i = 6
	mov rax, QWORD PTR [rsi + 48]  # key = a[6]
	mov rdx, 5                      # j = 5
.i6_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i6_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i6_done
	jmp .i6_loop
.i6_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# i = 7
	mov rax, QWORD PTR [rsi + 56]  # key = a[7]
	mov rdx, 6                      # j = 6
.i7_loop:
	cmp QWORD PTR [rsi + 8*rdx], rax
	jle .i7_done
	mov r8, QWORD PTR [rsi + 8*rdx]
	mov QWORD PTR [rsi + 8*rdx + 8], r8
	dec rdx
	js .i7_done
	jmp .i7_loop
.i7_done:
	mov QWORD PTR [rsi + 8*rdx + 8], rax

	# Advance to next group
	add rsi, 64
	dec rdi
	jnz .group_loop

	ret

.check_groups:
	test rdi, rdi
	jz .ret
	jmp .group_loop

.ret:
	ret

	.size sort8, .-sort8
