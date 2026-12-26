/* prefix_sum: computes inclusive prefix sums */
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    xorl %eax, %eax          # running sum = 0
    testq %rdi, %rdi
    jle .Lreturn             # if n <= 0 (shouldn't happen but safe)
    xorl %ecx, %ecx          # i = 0

.Lloop:
    addq (%rsi,%rcx,8), %rax # rax += a[i]
    movq %rax, (%rdx,%rcx,8) # out[i] = rax
    incq %rcx                # i++
    cmpq %rdi, %rcx
    jl .Lloop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
