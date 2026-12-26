.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %r12
    push %r13
    xor %r9, %r9                # t = 0
    jmp .Louter_check
.Louter_loop:
    mov (%rcx, %r9, 8), %r10    # key = keys[t]
    xor %r11, %r11              # low = 0
    mov %rdi, %r12              # high = n
    jmp .Lbin_check
.Lbin_loop:
    mov %r11, %r13
    add %r12, %r13
    shr $1, %r13                # mid = (low + high) / 2
    mov (%rsi, %r13, 8), %rax   # rax = sorted[mid]
    cmp %r10, %rax              # compare key with sorted[mid]
    jl .Lless                   # if sorted[mid] < key
    mov %r13, %r12              # high = mid
    jmp .Lbin_check
.Lless:
    lea 1(%r13), %r11           # low = mid + 1
.Lbin_check:
    cmp %r11, %r12
    jl .Lbin_loop
    mov %r11, (%r8, %r9, 8)     # idx[t] = low
    inc %r9
.Louter_check:
    cmp %r9, %rdx
    jl .Louter_loop
    pop %r13
    pop %r12
    ret
.size lower_bound, .-lower_bound
