.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # System V AMD64 calling convention:
    # RDI = n (long)
    # RSI = sorted (const long*)
    # RDX = q (long)
    # RCX = keys (const long*)
    # R8  = idx (long*)
    #
    # All registers used are caller-saved (RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11).
    # No callee-saved registers are modified.

    mov %rdi, %r9        # r9 = n (constant)
    mov %rdx, %r11       # r11 = q (loop counter)
    test %r11, %r11
    jz 1f                # if q == 0 return (though q >= 1 per specification)

.outer_loop:
    xor %r10, %r10       # r10 = low = 0
    mov %r9, %rdx        # rdx = high = n
    jmp .bs_test         # enter binary search loop

.bs_loop:
    mov %r10, %rax
    add %rdx, %rax
    shr $1, %rax         # rax = mid = (low + high) / 2
    mov (%rsi,%rax,8), %rdi   # rdi = val = sorted[mid]
    cmp (%rcx), %rdi           # compare val with key (key at rcx)
    lea 1(%rax), %rdi          # rdi = mid + 1
    cmovl %rdi, %r10           # if val < key (signed), low = mid + 1
    cmovge %rax, %rdx          # if val >= key, high = mid

.bs_test:
    cmp %r10, %rdx
    jg .bs_loop                # continue while low < high

    mov %r10, (%r8)        # store result (low == high)
    add $8, %rcx           # advance keys pointer
    add $8, %r8            # advance idx pointer
    dec %r11
    jnz .outer_loop

1:
    ret
.size lower_bound, .-lower_bound
