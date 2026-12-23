    .text
    .globl histogram
histogram:
    # Zero out hist array
    xorl %eax, %eax
.Lzero_loop:
    testq %rdx, %rdx
    jle .Lzero_done
    movq $0, (%rcx, %rax, 8)
    incq %rax
    decq %rdx
    jmp .Lzero_loop
.Lzero_done:

    # Check if n <= 0 (shouldn't happen, but safety)
    testq %rsi, %rsi
    jle .Ldone

    # Count elements
    xorl %eax, %eax          # i = 0
.Lcount_loop:
    cmpq %rsi, %rax
    jge .Ldone
    movq (%rdi, %rax, 8), %r8   # val = data[i]
    incq (%rcx, %r8, 8)         # hist[val]++
    incq %rax
    jmp .Lcount_loop

.Ldone:
    ret
