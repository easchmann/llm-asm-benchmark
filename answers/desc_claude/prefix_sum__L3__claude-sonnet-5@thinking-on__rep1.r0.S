.globl prefix_sum
.text
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %rax, %rax        # running sum
    xor %rcx, %rcx        # index
1:
    cmp %rdi, %rcx
    jge 2f
    addq (%rsi,%rcx,8), %rax
    movq %rax, (%rdx,%rcx,8)
    inc %rcx
    jmp 1b
2:
    ret
