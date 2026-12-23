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
	lea     8(%rcx), %rdx     # rdx = 8*i
	mov     (%rax,%rdx), %r8  # r8 = key

	# j = i - 1
	sub     $1, %rcx          # rcx = i - 1 = j

.Lj_loop:
	cmp     $0, %rcx
	js      .Lstore_key       # j < 0, stop (signed, but j is non-negative here)
	# Actually j >= 0: since rcx >= 0
	cmp     $0, %rcx
	jl      .Lstore_key

	# compare a[j] > key (signed)
	lea     8(%rcx), %rdx     # rdx = 8*j
	mov     (%rax,%rdx), %rdx # rdx = a[j]
	cmp     %r8, %rdx         # compare a[j] with key
	jle     .Lstore_key       # if a[j] <= key, stop

	# a[j+1] = a[j]
	lea     16(%rcx), %rdx    # rdx = 8*(j+1)
	mov     (%rax,8*%rcx), %rdx
	mov     %rdx, (%rax,%rdx)

	# j = j - 1
	sub     $1, %rcx
	jmp     .Lj_loop

.Lstore_key:
	# store key at a[j+1]
	# j = rcx, so j+1 = rcx+1
	lea     16(%rcx), %rdx    # 8*(j+1) = 8*rcx + 8 ... wait
	# 8*(rcx+1) = 8*rcx + 8
	lea     8(%rcx), %rdx
	shl     $3, %rdx          # rdx = 8*(rcx+1)? No.
	# Let me redo: rcx = j. We want to store at a[j+1] = rax + 8*(j+1) = rax + 8*rcx + 8
	lea     8(%rax,%rcx,8), %rdx
	mov     %r8, (%rdx)

	# i = i + 1 (rcx was j = i-1, so i = rcx+1)
	# Actually we need to restore i for the outer loop.
	# rcx = j = i - 1, so i = rcx + 1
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
