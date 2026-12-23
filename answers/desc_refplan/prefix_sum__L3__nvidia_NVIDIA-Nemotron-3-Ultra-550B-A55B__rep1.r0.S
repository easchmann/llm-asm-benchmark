.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor rax, rax          # running sum = 0
    xor rcx, rcx          # i = 0
    test rdi, rdi         # n >= 1 per spec, but guard anyway
    jle .Lend
.Lloop:
    add rax, [rsi + rcx*8]  # rax += a[i]
    mov [rdx + rcx*8], rax  # out[i] = rax
    inc rcx
    cmp rcx, rdi
    jne .Lloop
.Lend:
    ret
.size prefix_sum, .-prefix_sum
