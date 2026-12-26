    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     r8, rsi           # r8 = input pointer
    mov     r9, rdx           # r9 = output pointer
    xor     r10, r10          # r10 = running sum s = 0

    mov     r11, rdi          # r11 = n
    shr     r11, 2            # r11 = n / 4
    test    r11, r11
    jz      .tail

.align 16
.loop4:
    mov     rax, [r8]
    add     r10, rax
    mov     [r9], r10
    mov     rax, [r8+8]
    add     r10, rax
    mov     [r9+8], r10
    mov     rax, [r8+16]
    add     r10, rax
    mov     [r9+16], r10
    mov     rax, [r8+24]
    add     r10, rax
    mov     [r9+24], r10
    add     r8, 32
    add     r9, 32
    dec     r11
    jnz     .loop4

.tail:
    mov     rcx, rdi          # rcx = n
    and     rcx, 3            # rcx = n % 4
    test    rcx, rcx
    jz      .done

    mov     rax, [r8]
    add     r10, rax
    mov     [r9], r10
    dec     rcx
    test    rcx, rcx
    jz      .done

    mov     rax, [r8+8]
    add     r10, rax
    mov     [r9+8], r10
    dec     rcx
    test    rcx, rcx
    jz      .done

    mov     rax, [r8+16]
    add     r10, rax
    mov     [r9+16], r10

.done:
    ret
