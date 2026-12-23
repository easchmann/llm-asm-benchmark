.globl lower_bound
.text

lower_bound:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers according to plan
    movq %rdi, %r11          # r11 = n (must be preserved)
    movq %rsi, %r14          # r14 = sorted base
    movq %rdx, %r15          # r15 = q (outer loop counter)
    movq %rcx, %r12          # r12 = keys pointer
    movq %r8, %r13           # r13 = idx pointer

    # If q == 0, we can skip everything (though spec says q >= 1, safe)
    testq %r15, %r15
    jz .Ldone

.Louter:
    # Load current key
    movq (%r12), %rdx

    # Set lo = 0, hi = n
    xorl %eax, %eax          # eax = 0 (also clears upper bits)
    movq %r11, %rbx          # rbx = n

.Linner:
    cmpq %rbx, %rax
    jge .Lstore              # if lo >= hi, exit inner loop

    # mid = lo + (hi - lo) / 2
    movq %rax, %rcx          # rcx = lo
    subq %rax, %rbx          # rbx = hi - lo (temporary)
    shrq %rbx                # rbx = (hi - lo) / 2
    addq %rbx, %rcx          # rcx = lo + (hi - lo) / 2 = mid
    movq %r11, %rbx          # restore rbx = n (original hi)

    # Load sorted[mid]
    movq (%r14,%rcx,8), %rsi

    # Compare sorted[mid] < key
    cmpq %rdx, %rsi
    jge .Lelse               # if sorted[mid] >= key, go to else

    # sorted[mid] < key: lo = mid + 1
    leaq 1(%rcx), %rax
    jmp .Linner

.Lelse:
    # sorted[mid] >= key: hi = mid
    movq %rcx, %rbx
    jmp .Linner

.Lstore:
    # idx[t] = lo
    movq %rax, (%r13)

    # Advance pointers and decrement counter
    addq $8, %r12
    addq $8, %r13
    decq %r15
    jnz .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
