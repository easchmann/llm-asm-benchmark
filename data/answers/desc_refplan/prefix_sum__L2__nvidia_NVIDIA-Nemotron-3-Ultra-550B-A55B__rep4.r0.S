.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)

    xorq    %rax, %rax        # running sum = 0
    xorq    %rcx, %rcx        # index i = 0

.Lloop:
    addq    (%rsi, %rcx, 8), %rax   # rax += a[i]
    movq    %rax, (%rdx, %rcx, 8)   # out[i] = rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    ret

.size prefix_sum, .-prefix_sum
