# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = a
    mov %rdx, %r14    # r14 = counts
    xor %r15, %r15    # r15 = i = 0

    cmp $0, %r12
    jle .Lpopcount_done

.Lpopcount_loop:
    # Load a[i]
    mov (%r13, %r15, 8), %rax

    # Count bits in %rax using the "clear lowest set bit" method
    mov %rax, %rcx
    xor %rbx, %rbx    # rbx = count = 0

    test %rcx, %rcx
    jz .Lpopcount_store

.Lpopcount_count:
    # v = v & (v - 1)
    mov %rcx, %r11
    dec %r11
    and %r11, %rcx
    inc %rbx
    test %rcx, %rcx
    jnz .Lpopcount_count

.Lpopcount_store:
    # Store count to counts[i]
    mov %rbx, (%r14, %r15, 8)

    # i++
    inc %r15
    cmp %r15, %r12
    jl .Lpopcount_loop

.Lpopcount_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size popcount, .-popcount
