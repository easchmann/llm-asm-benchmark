.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    // rdi = n, rsi = a, rdx = out
    xorl %eax, %eax        // rax = 0 (running sum)
    xorl %ecx, %ecx        // rcx = i = 0

.Lloop:
    cmpq %rdi, %rcx        // compare i with n
    jge .Ldone             // if i >= n, exit
    movq (%rsi,%rcx,8), %r8 // r8 = a[i]
    addq %r8, %rax          // rax += a[i]
    movq %rax, (%rdx,%rcx,8) // out[i] = rax
    incq %rcx               // i++
    jmp .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
