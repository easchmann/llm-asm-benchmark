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
    cmpq    %rdi, %rcx        # if i >= n, exit
    jge     .Ldone

    movq    (%rsi,%rcx,8), %r8    # load a[i]
    addq    %r8, %rax             # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)   # out[i] = sum

    incq    %rcx                  # i++
    jmp     .Lloop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
