	.text
	.globl sort8
	.type sort8, @function

sort8:
	# rdi = n, rsi = a
	# number of groups = n / 8
	shr     $3, %rdi          # rdi = n / 8 (group count)

	# rsi = a (base pointer)
.Louter:
	cmp     $0, %rdi
	jle     .Ldone            # no more groups

	mov     %rsi, %rax        # rax = &a[0] (base of this group)

	# We will do insertion sort on 8 elements starting at rax.
	# Elements are at rax + 8*0, rax + 8*1, ..., rax + 8*7.

	# i from 1 to 7
	mov     $1, %rcx          # rcx = i

.Li_loop:
	cmp     $8, %rcx
	jge     .Lnext_group      # i >= 8, done with this group

	# key = a[i]
	mov     8(%rax,%rcx,8), %r8  # r8 = key = a[i]

	# j = i - 1
	dec     %rcx          # rcx = j = i - 1

.Lj_loop:
	# Check if j < 0
	cmp     $0, %rcx
	jl      .Lstore_key       # if j < 0, stop

	# compare a[j] > key (signed)
	cmp     %r8, 8(%rax,%rcx,8)  # compare a[j] with key
	jle     .Lstore_key       # if a[j] <= key, stop

	# a[j+1] = a[j]
	mov     8(%rax,%rcx,8), %rdx
	mov     %rdx, 16(%rax,%rcx,8)

	# j = j - 1
	dec     %rcx
	jmp     .Lj_loop

.Lstore_key:
	# store key at a[j+1]
	# If j >= 0, j+1 = rcx+1, address = rax + 8*(rcx+1) = rax + 8*rcx + 8
	# If j < 0 (i.e., j = -1), j+1 = 0, address = rax + 8*(rcx+1) = rax + 8*(-1+1) = rax + 0
	mov     %r8, 8(%rax,%rcx,8)

	# i = i + 1 (rcx was j, so i = rcx+1)
	inc     %rcx

	jmp     .Li_loop

.Lnext_group:
	# advance to next group
	add     $64, %rsi
	dec     %rdi
	jmp     .Louter

.Ldone:
	ret

	.size sort8, .-sort8
