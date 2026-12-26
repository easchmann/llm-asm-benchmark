.globl histogram
histogram:
    // Clear hist array
    // rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor %rax, %rax           // clear index for bins
    test %rdx, %rdx          // if nbins <= 0, skip clearing (but nbins >= 1)
    jle .Lcount_start        // safety, though nbins >= 1
    
.Lclear_loop:
    movq $0, (%rcx,%rax,8)   // hist[rax] = 0
    incq %rax
    cmpq %rdx, %rax
    jl .Lclear_loop

.Lcount_start:
    xor %rax, %rax           // clear data index
    test %rdi, %rdi          // if n <= 0, skip counting (n >= 1)
    jle .Ldone

.Lcount_loop:
    movq (%rsi,%rax,8), %r8  // r8 = data[i]
    addq $1, (%rcx,%r8,8)    // hist[data[i]]++
    incq %rax
    cmpq %rdi, %rax
    jl .Lcount_loop

.Ldone:
    ret
