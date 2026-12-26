.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor %rax, %rax          /* running sum */
    xor %rcx, %rcx          /* index */

    test %rdi, %rdi
    jle .Ldone

.Lloop:
    movq (%rsi,%rcx,8), %r8
    addq %r8, %rax
    movq %rax, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop

.Ldone:
    ret

.size prefix_sum,.-prefix_sum
