    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to callee-saved registers
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # sorted
    mov     %rdx, %r14          # q
    mov     %rcx, %r15          # keys
    mov     %r8, %rbx           # idx

    xor     %ecx, %ecx          # t = 0
.Louter:
    cmp     %r14, %rcx          # t < q
    jge     .Ldone

    # Load key = keys[t]
    mov     (%r15,%rcx,8), %rax

    # Binary search: lo = 0, hi = n
    xor     %esi, %esi          # lo = 0
    mov     %r12, %rdx          # hi = n
.Lbin:
    cmp     %rdx, %rsi          # while (lo < hi)
    jge     .Lbin_done

    # mid = lo + (hi - lo) / 2
    mov     %rdx, %rdi          # rdi = hi
    sub     %rsi, %rdi          # rdi = hi - lo
    shr     $1, %rdi            # rdi = (hi - lo) / 2
    add     %rsi, %rdi          # rdi = lo + (hi - lo) / 2

    # Compare sorted[mid] with key
    cmp     %rax, (%r13,%rdi,8)
    jge     .Lgreater_or_equal  # if sorted[mid] >= key -> hi = mid
    # else sorted[mid] < key -> lo = mid + 1
    lea     1(%rdi), %rsi
    jmp     .Lbin

.Lgreater_or_equal:
    mov     %rdi, %rdx          # hi = mid
    jmp     .Lbin

.Lbin_done:
    # idx[t] = lo
    mov     %rsi, (%rbx,%rcx,8)
    inc     %rcx                # t++
    jmp     .Louter

.Ldone:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size lower_bound, .-lower_bound
