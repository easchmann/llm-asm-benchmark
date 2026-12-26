    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # System V ABI:
    #   %rdi = n
    #   %rsi = a (const long *)
    #   %rdx = out (long *)

    testq %rdi, %rdi
    je    .L_done

    movq  %rsi, %r8       # r8 = a
    movq  %rdx, %r9       # r9 = out
    xorl  %ecx, %ecx      # i = 0
    xorl  %eax, %eax      # sum = 0

.L_loop:
    movq  (%r8, %rcx, 8), %rdx   # load a[i]
    addq  %rdx, %rax             # sum += a[i]
    movq  %rax, (%r9, %rcx, 8)   # out[i] = sum
    incq  %rcx                   # i++
    cmpq  %rdi, %rcx             # compare i with n
    jl    .L_loop                # if i < n, continue

.L_done:
    ret

    .size prefix_sum, .-prefix_sum
