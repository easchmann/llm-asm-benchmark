    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    xor    %r12d, %r12d         # t = 0
.Louter_loop:
    cmp    %rdx, %r12
    jge    .Ldone

    mov    (%rcx,%r12,8), %r10  # key = keys[t]
    xor    %r9d, %r9d           # lo = 0
    mov    %rdi, %r11           # hi = n

.Lwhile:
    cmp    %r9, %r11
    jle    .Lendwhile
    mov    %r11, %rax           # rax = hi
    sub    %r9, %rax            # rax = hi - lo
    shr    $1, %rax             # rax = (hi - lo) / 2
    lea    (%r9,%rax), %rax     # rax = mid
    cmp    %r10, (%rsi,%rax,8)  # compare sorted[mid] with key
    setge  %bl                  # bl = (sorted[mid] >= key)
    movzbl %bl, %ebx
    add    $1, %rax
    test   %bl, %bl
    cmovz  %rax, %r9            # if sorted[mid] < key, lo = mid+1
    add    $-1, %rax            # rax = mid again
    test   %bl, %bl
    cmovnz %rax, %r11           # if sorted[mid] >= key, hi = mid
    jmp    .Lwhile

.Lendwhile:
    mov    %r9, (%r8,%r12,8)    # idx[t] = lo
    add    $1, %r12
    jmp    .Louter_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
