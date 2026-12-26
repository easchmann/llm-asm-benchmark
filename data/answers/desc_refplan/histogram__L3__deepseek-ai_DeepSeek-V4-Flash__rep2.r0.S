    .text
    .globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Clear hist array (stores 0 in each bin)
    xor    %eax, %eax                 # loop index for bins
.Lclear_loop:
    cmp    %rdx, %rax                 # rax < nbins?
    jge    .Lclear_done
    movq   $0, (%rcx,%rax,8)          # hist[rax] = 0
    inc    %rax
    jmp    .Lclear_loop

.Lclear_done:
    # Count occurrences
    xor    %eax, %eax                 # loop index for data
.Lcount_loop:
    cmp    %rdi, %rax                 # rax < n?
    jge    .Ldone
    movq   (%rsi,%rax,8), %r8         # r8 = data[rax]
    incq   (%rcx,%r8,8)               # hist[r8]++
    inc    %rax
    jmp    .Lcount_loop

.Ldone:
    ret
