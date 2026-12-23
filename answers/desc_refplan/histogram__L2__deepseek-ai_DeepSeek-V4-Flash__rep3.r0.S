    .text
    .globl histogram
histogram:
    # Clear hist
    xor %eax, %eax              # i = 0
clear_loop:
    cmp %rdx, %rax              # i < nbins?
    jge clear_done
    movq $0, (%rcx,%rax,8)      # hist[i] = 0
    inc %rax
    jmp clear_loop
clear_done:

    # Count
    xor %eax, %eax              # i = 0
count_loop:
    cmp %rdi, %rax              # i < n?
    jge count_done
    movq (%rsi,%rax,8), %r8     # r8 = data[i]
    incq (%rcx,%r8,8)           # hist[data[i]]++
    inc %rax
    jmp count_loop
count_done:

    ret
