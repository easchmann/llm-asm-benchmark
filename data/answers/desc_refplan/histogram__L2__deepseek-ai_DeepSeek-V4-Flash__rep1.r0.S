.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    testq %rdx, %rdx
    jle .Ldone                # if nbins <= 0, nothing to do

    # Clear hist
    xorl %eax, %eax
.Lclear_loop:
    movq $0, (%rcx,%rax,8)
    incq %rax
    cmpq %rdx, %rax
    jl .Lclear_loop

    # Count loop
    xorl %eax, %eax
.Lcount_loop:
    cmpq %rdi, %rax          # if i >= n, done
    jge .Ldone

    movq (%rsi,%rax,8), %r8  # r8 = data[i]
    incq (%rcx,%r8,8)        # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop

.Ldone:
    ret
