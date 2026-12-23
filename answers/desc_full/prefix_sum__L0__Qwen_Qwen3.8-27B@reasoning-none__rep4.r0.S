    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # System V ABI:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = out

    pushq %rbp
    movq %rsp, %rbp

    movq %rdi, %r10      # r10 = n
    movq %rsi, %r11      # r11 = a
    movq %rdx, %r12      # r12 = out
    xorl %eax, %eax      # rax = s (accumulator)

    # Main scalar loop
    testq %r10, %r10
    jle .Ldone

.Lloop:
    movq (%r11), %r8     # r8 = a[i]
    addq %r8, %rax       # s += a[i]
    movq %rax, (%r12)    # out[i] = s
    addq $8, %r11        # a += 8
    addq $8, %r12        # out += 8
    decq %r10            # n--
    testq %r10, %r10
    jg .Lloop

.Ldone:
    popq %rbp
    ret
