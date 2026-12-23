.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # Arguments:
    #   rdi = n (number of elements, >= 1)
    #   rsi = a (input array)
    #   rdx = out (output array)
    #
    # Registers used:
    #   rax = remaining element counter
    #   rcx = main loop counter (n/4)
    #   r8  = current input pointer (a)
    #   r9  = current output pointer (out)
    #   r10 = running prefix sum (accumulator)
    #   r11 = temporary load register

    mov     rax, rdi            # rax = n
    test    rax, rax
    jz      .Lreturn            # n >= 1 per spec, but handle 0 safely

    mov     r8, rsi             # r8 = a
    mov     r9, rdx             # r9 = out

    # Process first element to initialize running sum
    mov     r10, [r8]           # r10 = a[0]
    mov     [r9], r10           # out[0] = a[0]

    lea     r8, [r8 + 8]        # advance input pointer
    lea     r9, [r9 + 8]        # advance output pointer
    dec     rax                 # decrement count (processed 1)
    jz      .Lreturn            # if n==1, done

    # Main loop: process 4 elements per iteration
    mov     rcx, rax
    shr     rcx, 2              # rcx = (n-1) / 4
    jz      .Ltail              # if less than 4 remaining, jump to tail

    .p2align 4
.Lloop4:
    # Element 1
    mov     r11, [r8]
    add     r10, r11
    mov     [r9], r10

    # Element 2
    mov     r11, [r8 + 8]
    add     r10, r11
    mov     [r9 + 8], r10

    # Element 3
    mov     r11, [r8 + 16]
    add     r10, r11
    mov     [r9 + 16], r10

    # Element 4
    mov     r11, [r8 + 24]
    add     r10, r11
    mov     [r9 + 24], r10

    add     r8, 32              # advance input by 4*8
    add     r9, 32              # advance output by 4*8
    dec     rcx
    jnz     .Lloop4

.Ltail:
    # Process remaining 0-3 elements
    and     rax, 3              # rax = (n-1) % 4
    jz      .Lreturn

.Ltail_loop:
    mov     r11, [r8]
    add     r10, r11
    mov     [r9], r10
    add     r8, 8
    add     r9, 8
    dec     rax
    jnz     .Ltail_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
