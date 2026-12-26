    .text
    .globl prefix_sum
    .type prefix_sum, @function
    .size prefix_sum, . - prefix_sum

prefix_sum:
    mov     rax, rdi        # rax = n
    mov     rcx, rsi        # rcx = a (input array)
    mov     r8,  rdx        # r8  = out (output array)
    xor     r9, r9          # r9  = running sum s = 0

    # Split n into main loop (multiple of 8) and tail
    mov     r10, rax
    and     r10, 7          # r10 = n % 8 (tail count)
    shr     rax, 3          # rax = n / 8 (main loop iterations)

.Lmain:
    jz      .Ltail
    add     r9, [rcx]
    mov     [r8], r9
    add     r9, [rcx+8]
    mov     [r8+8], r9
    add     r9, [rcx+16]
    mov     [r8+16], r9
    add     r9, [rcx+24]
    mov     [r8+24], r9
    add     r9, [rcx+32]
    mov     [r8+32], r9
    add     r9, [rcx+40]
    mov     [r8+40], r9
    add     r9, [rcx+48]
    mov     [r8+48], r9
    add     r9, [rcx+56]
    mov     [r8+56], r9
    add     rcx, 64
    add     r8, 64
    dec     rax
    jmp     .Lmain

.Ltail:
    jz      .Ldone
.Ltail_loop:
    add     r9, [rcx]
    mov     [r8], r9
    add     rcx, 8
    add     r8, 8
    dec     r10
    jnz     .Ltail_loop

.Ldone:
    ret
