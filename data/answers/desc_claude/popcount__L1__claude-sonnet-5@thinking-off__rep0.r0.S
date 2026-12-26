.text
.globl popcount
.type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    xor %rcx, %rcx          # i = 0

    test %rdi, %rdi
    jle .Ldone

.Lloop:
    movq (%rsi, %rcx, 8), %rax
    popcnt %rax, %rax
    movq %rax, (%rdx, %rcx, 8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lloop

.Ldone:
    ret

.size popcount, .-popcount
