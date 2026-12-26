.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)
    # Returns void

    mov     rax, rdi            # rax = n
    xor     rcx, rcx            # rcx = running sum (s)
    xor     r8, r8              # r8 = index (i)

    # Handle small n (<= 3) without entering the unrolled loop
    cmp     rax, 3
    jle     .Lcleanup_check

    # Main loop: process 4 elements per iteration
    .p2align 4
.Lloop4:
    prefetcht0 [rsi + r8*8 + 256]  # Prefetch input ahead

    add     rcx, [rsi + r8*8]
    mov     [rdx + r8*8], rcx

    add     rcx, [rsi + r8*8 + 8]
    mov     [rdx + r8*8 + 8], rcx

    add     rcx, [rsi + r8*8 + 16]
    mov     [rdx + r8*8 + 16], rcx

    add     rcx, [rsi + r8*8 + 24]
    mov     [rdx + r8*8 + 24], rcx

    add     r8, 4
    cmp     r8, rax
    jl      .Lloop4

    # Cleanup for remaining 0-3 elements
.Lcleanup_check:
    cmp     r8, rax
    jge     .Lreturn

.Lcleanup_loop:
    add     rcx, [rsi + r8*8]
    mov     [rdx + r8*8], rcx
    inc     r8
    cmp     r8, rax
    jl      .Lcleanup_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
