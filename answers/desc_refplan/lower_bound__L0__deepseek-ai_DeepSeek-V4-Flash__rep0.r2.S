.globl lower_bound
.text

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq %rbx                # save callee-saved
    movq %rdi, %rbx           # rbx = n (preserve)
    testq %rdx, %rdx
    jz .Ldone

.Lkey_loop:
    movq (%rcx), %r10          # r10 = current key
    xorl %r11d, %r11d          # lo = 0
    movq %rbx, %rax            # hi = n

.Lsearch_loop:
    cmpq %rax, %r11
    jge .Lstore                # if lo >= hi, done

    movq %rax, %r9
    subq %r11, %r9             # r9 = hi - lo
    shrq %r9                   # r9 = (hi - lo) / 2
    addq %r11, %r9             # r9 = mid

    movq (%rsi,%r9,8), %rdi    # rdi = sorted[mid]
    cmpq %r10, %rdi
    jge .Lhi_mid

    # sorted[mid] < key -> lo = mid + 1
    leaq 1(%r9), %r11
    jmp .Lsearch_loop

.Lhi_mid:
    # sorted[mid] >= key -> hi = mid
    movq %r9, %rax
    jmp .Lsearch_loop

.Lstore:
    movq %r11, (%r8)           # idx[t] = lo
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Lkey_loop

.Ldone:
    popq %rbx
    ret
