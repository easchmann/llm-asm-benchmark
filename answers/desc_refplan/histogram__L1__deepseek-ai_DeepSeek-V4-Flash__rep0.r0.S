.globl histogram
.text

histogram:
    # Clear hist
    xorl %eax, %eax              # bin index b = 0
.Lclear:
    cmpq %rdx, %rax              # b < nbins?
    jge .Lcount_start
    movq $0, (%rcx,%rax,8)       # hist[b] = 0
    incq %rax
    jmp .Lclear

.Lcount_start:
    xorl %eax, %eax              # data index i = 0
.Lcount:
    cmpq %rdi, %rax              # i < n?
    jge .Ldone
    movq (%rsi,%rax,8), %r8      # r8 = data[i]
    incq (%rcx,%r8,8)            # hist[data[i]]++
    incq %rax
    jmp .Lcount

.Ldone:
    ret
