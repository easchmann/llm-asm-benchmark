.globl histogram

histogram:
    # Clear hist
    xor %eax, %eax                  # eax = 0 (index over bins)
.Lclear_loop:
    cmp %rdx, %rax                  # if (index >= nbins) exit
    jge .Lcount_start
    movq $0, (%rcx,%rax,8)          # hist[index] = 0
    inc %rax
    jmp .Lclear_loop

.Lcount_start:
    # Count occurrences in data
    xor %eax, %eax                  # index over data
.Lcount_loop:
    cmp %rdi, %rax                  # if (index >= n) exit
    jge .Ldone
    movq (%rsi,%rax,8), %r8         # r8 = data[index]
    incq (%rcx,%r8,8)               # hist[data[index]]++
    inc %rax
    jmp .Lcount_loop

.Ldone:
    ret
