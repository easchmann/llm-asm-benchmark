.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24

    # Save arguments in non-volatile or convenient registers
    movq %rcx, %rbx      # rbx = keys (4th argument)
    movq %r8, %r11       # r11 = idx  (5th argument)
    movq %rdx, %r9       # r9  = q    (3rd argument)
    xorq %r12, %r12      # r12 = t = 0 (loop index)

.LoopKeys:
    cmpq %r12, %r9
    jge .LEnd

    movq (%rbx,%r12,8), %r8   # r8 = keys[t]
    xorq %rdx, %rdx           # low = 0
    movq %rdi, %rcx           # high = n

.LWhile:
    cmpq %rdx, %rcx
    jge .LEndWhile

    movq %rdx, %rax
    addq %rcx, %rax
    shrq $1, %rax             # mid = (low + high) / 2
    movq (%rsi,%rax,8), %r10  # r10 = sorted[mid]
    cmpq %r8, %r10            # compare key with sorted[mid]
    leaq 1(%rax), %r10        # r10 = mid + 1
    cmovl %r10, %rdx          # if sorted[mid] < key: low = mid + 1
    cmovge %rax, %rcx         # else: high = mid
    jmp .LWhile

.LEndWhile:
    movq %rdx, (%r11,%r12,8)  # idx[t] = low
    incq %r12
    jmp .LoopKeys

.LEnd:
    popq %r12
    .cfi_def_cfa_offset 16
    popq %rbx
    .cfi_def_cfa_offset 8
    ret

.size lower_bound, .-lower_bound
