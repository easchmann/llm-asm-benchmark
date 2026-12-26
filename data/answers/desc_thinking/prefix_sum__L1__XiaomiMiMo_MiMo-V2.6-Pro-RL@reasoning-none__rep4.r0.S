    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = a (input array pointer)
    #   rdx = out (output array pointer)

    xorq    %rcx, %rcx          # rcx = running sum (s)
    xorq    %rax, %rax          # rax = index i = 0

.loop:
    cmpq    %rdi, %rax
    jge     .done               # if i >= n, exit

    # s = s + a[i]
    addq    (%rsi, %rax, 8), %rcx
    # out[i] = s
    movq    %rcx, (%rdx, %rax, 8)
    
    # Increment i
    incq    %rax
    jmp     .loop

.done:
    ret
.size prefix_sum, .-prefix_sum
