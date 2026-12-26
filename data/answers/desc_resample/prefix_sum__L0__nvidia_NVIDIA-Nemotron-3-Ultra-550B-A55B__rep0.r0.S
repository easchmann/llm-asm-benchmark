.section .text
.global prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (long), rsi = a (const long*), rdx = out (long*)
    mov %rdi, %rcx        # rcx = n (loop counter)
    mov %rsi, %r8         # r8 = current input pointer
    mov %rdx, %r9         # r9 = current output pointer
    xor %rax, %rax        # rax = running sum = 0
    test %rcx, %rcx
    jle .Lend             # if n <= 0, nothing to do (n >= 1 per spec, but safe)
.Lloop:
    add (%r8), %rax       # rax += *a
    mov %rax, (%r9)       # *out = rax
    add $8, %r8           # advance a pointer
    add $8, %r9           # advance out pointer
    dec %rcx              # decrement element count
    jnz .Lloop            # loop until rcx == 0
.Lend:
    ret
.size prefix_sum, .-prefix_sum
