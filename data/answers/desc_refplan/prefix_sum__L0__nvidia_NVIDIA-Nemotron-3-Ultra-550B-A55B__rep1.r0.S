.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = a (const long*)
     * rdx = out (long*)
     *
     * Return: void
     * Caller-saved registers free to use: rax, rcx, rdx, rsi, rdi, r8-r11
     */

    mov     %rdi, %rcx        # rcx = n (loop counter)
    xor     %rax, %rax        # rax = running sum s = 0

.Lloop:
    mov     (%rsi), %r8       # r8 = a[i]
    add     %r8, %rax         # s += a[i]
    mov     %rax, (%rdx)      # out[i] = s
    add     $8, %rsi          # a++
    add     $8, %rdx          # out++
    dec     %rcx              # n--
    jnz     .Lloop            # while (n != 0)

    ret
.size prefix_sum, .-prefix_sum
