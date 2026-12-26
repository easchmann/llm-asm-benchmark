    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V AMD64 calling convention:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xorl %eax, %eax          # running sum = 0
    xorl %ecx, %ecx          # i = 0

loop:
    cmpq %rdi, %rcx          # if i >= n, done
    jge done

    movq (%rsi,%rcx,8), %r8  # temp = a[i]
    addq %r8, %rax           # sum += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = sum

    incq %rcx                # i++
    jmp loop

done:
    ret

    .size prefix_sum, .-prefix_sum
