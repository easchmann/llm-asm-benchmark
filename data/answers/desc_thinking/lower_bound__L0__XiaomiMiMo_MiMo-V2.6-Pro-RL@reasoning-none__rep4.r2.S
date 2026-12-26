    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    xor    %eax, %eax            # t = 0
.Louter_loop:
    cmp    %rdx, %rax
    jge    .Ldone

    mov    (%rcx,%rax,8), %r10   # key = keys[t]
    xor    %r11, %r11            # lo = 0
    mov    %rdi, %r9             # hi = n

.Lwhile:
    cmp    %r11, %r9
    jle    .Lendwhile
    mov    %r9, %r12
    sub    %r11, %r12
    shr    $1, %r12
    add    %r11, %r12            # mid = lo + (hi-lo)/2
    mov    (%rsi,%r12,8), %r13   # sorted[mid]
    cmp    %r10, %r13            # sorted[mid] < key ?
    jge    .Lelse
    lea    1(%r12), %r11         # lo = mid + 1
    jmp    .Lwhile
.Lelse:
    mov    %r12, %r9             # hi = mid
    jmp    .Lwhile

.Lendwhile:
    mov    %r11, (%r8,%rax,8)    # idx[t] = lo
    inc    %rax
    jmp    .Louter_loop

.Ldone:
    ret
