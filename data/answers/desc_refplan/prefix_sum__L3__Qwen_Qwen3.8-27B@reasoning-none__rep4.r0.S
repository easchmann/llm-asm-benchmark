.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rcx = index i, rax = running sum

    xor     rax, rax          # running sum = 0
    xor     rcx, rcx          # i = 0
    lea     r8, [rsi + rdi*8] # end pointer for a (a + n*8)

.loop:
    add     rax, [rsi]        # rax += a[i]
    mov     [rdx], rax        # out[i] = rax
    add     rsi, 8
    add     rdx, 8
    cmp     rsi, r8
    jne     .loop

    ret

.size prefix_sum, .-prefix_sum
