.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Arguments:
     *   rdi = n (count)
     *   rsi = a (input array)
     *   rdx = out (output array)
     *
     * Registers used:
     *   rax = running sum (s)
     *   rcx = loop index (i)
     *   r8  = temporary for loaded element
     */

    xorq    %rax, %rax          # s = 0
    xorq    %rcx, %rcx          # i = 0

.Lloop:
    cmpq    %rdi, %rcx          # compare i with n
    jge     .Lend               # if i >= n, exit loop

    movq    (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq    %r8, %rax              # s += a[i]
    movq    %rax, (%rdx, %rcx, 8)  # out[i] = s

    incq    %rcx                  # i++
    jmp     .Lloop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
