.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (input array)
     *   rdx = out (output array)
     *
     * Registers used:
     *   rax = running sum
     *   rcx = loop index i
     *   r8  = temporary for loading a[i]
     */

    xorl    %eax, %eax        # rax = 0 (running sum)
    xorl    %ecx, %ecx        # rcx = 0 (index i)

.Lloop:
    cmpq    %rdi, %rcx        # compare i with n
    jge     .Lend             # if i >= n, exit loop

    movq    (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq    %r8, %rax              # rax += a[i]
    movq    %rax, (%rdx, %rcx, 8)  # out[i] = rax

    incq    %rcx                   # i++
    jmp     .Lloop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
