.file "popcount.S"
.text
.globl popcount
.type popcount, @function

popcount:
    xor    %ecx, %ecx          # i = 0
.Lloop:
    mov    (%rsi,%rcx,8), %rax # v = a[i]
    popcnt %rax, %rax          # c = popcount(v)
    mov    %rax, (%rdx,%rcx,8) # counts[i] = c
    inc    %rcx                # i++
    cmp    %rdi, %rcx          # i < n ?
    jl     .Lloop
    ret

.size popcount, .-popcount
