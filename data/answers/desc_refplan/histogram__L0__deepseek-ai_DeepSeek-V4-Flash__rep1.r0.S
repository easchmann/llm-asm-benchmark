.globl histogram
histogram:
    # Clear hist: for b = 0; b < nbins; b++ hist[b] = 0;
    xor %eax, %eax                  # b = 0
.Lclear_loop:
    cmp %rdx, %rax                  # b < nbins?
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)          # hist[b] = 0
    inc %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count: for i = 0; i < n; i++ hist[data[i]]++
    xor %eax, %eax                  # i = 0
.Lcount_loop:
    cmp %rdi, %rax                  # i < n?
    jge .Ldone
    movq (%rsi,%rax,8), %r8         # r8 = data[i]
    incq (%rcx,%r8,8)               # hist[data[i]]++
    inc %rax
    jmp .Lcount_loop
.Ldone:
    ret
