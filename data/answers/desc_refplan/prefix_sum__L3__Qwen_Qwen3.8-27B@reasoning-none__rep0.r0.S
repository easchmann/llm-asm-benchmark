    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Initialize running sum to 0
    xorq %rax, %rax

    # Loop
.Loop:
    # rax += a[i]
    movq (%rsi), %rcx
    addq %rcx, %rax

    # out[i] = rax
    movq %rax, (%rdx)

    # i++
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi

    jne .Loop

    ret

    .size prefix_sum, .-prefix_sum
