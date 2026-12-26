    .text
    .globl lower_bound
    .type lower_bound, @function
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
lower_bound:
    push %rbx
    xor %r11d, %r11d            # t = 0
.Louter:
    cmp %rdx, %r11
    jge .Ldone
    mov (%rcx,%r11,8), %r9      # key
    xor %eax, %eax              # lo = 0
    mov %rdi, %r10              # hi = n
.Linner:
    cmp %r10, %rax
    jge .Lstore
    mov %r10, %rbx
    sub %rax, %rbx
    shr $1, %rbx
    add %rax, %rbx              # mid
    cmp %r9, (%rsi,%rbx,8)      # sorted[mid] - key
    jl .Lless
    mov %rbx, %r10              # hi = mid
    jmp .Linner
.Lless:
    lea 1(%rbx), %rax           # lo = mid + 1
    jmp .Linner
.Lstore:
    mov %rax, (%r8,%r11,8)
    inc %r11
    jmp .Louter
.Ldone:
    pop %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
