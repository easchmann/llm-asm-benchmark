.globl histogram
.type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Clear hist array: for b = 0; b < nbins; b++ { hist[b] = 0 }
    xorq %rax, %rax           # rax = 0 (loop index)
    xorq %r8, %r8             # r8 = 0 (value to store)

clear_loop:
    cmpq %rdx, %rax           # compare rax (b) with nbins
    jge count_loop            # if b >= nbins, exit clear loop
    movq %r8, (%rcx,%rax,8)   # hist[b] = 0
    incq %rax                 # b++
    jmp clear_loop

    # Count loop: for i = 0; i < n; i++ { hist[data[i]]++ }
count_loop:
    xorq %rax, %rax           # rax = 0 (loop index i)

count_top:
    cmpq %rdi, %rax           # compare rax (i) with n
    jge done                  # if i >= n, exit
    movq (%rsi,%rax,8), %r8   # r8 = data[i]
    incq (%rcx,%r8,8)         # hist[r8]++
    incq %rax                 # i++
    jmp count_top

done:
    ret

.size histogram, .-histogram
