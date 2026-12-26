    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq %rdx, %rdx
    je .Lreturn

.Lkey_loop:
    # Load current key
    movq (%rcx), %r10          # r10 = keys[t]

    # Binary search initialization
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n

    # While lo < hi
.Lsearch:
    cmpq %r11, %rax            # Compare hi vs lo
    jbe .Lfound                # If lo >= hi, done

    # mid = (lo + hi) >> 1
    leaq (%r11,%rax), %r9      # r9 = lo + hi
    shrq $1, %r9              # r9 = mid

    # Compare sorted[mid] < key
    movq (%rsi,%r9,8), %r12   # r12 = sorted[mid]
    cmpq %r12, %r10           # compare key vs sorted[mid]  (r10 - r12)
    # If key < sorted[mid], set hi = mid; else (key >= sorted[mid]) lo = mid+1
    jl .Lset_hi               # key < sorted[mid] => hi = mid

    # key >= sorted[mid] => lo = mid + 1
    leaq 1(%r9), %r11
    jmp .Lsearch

.Lset_hi:
    movq %r9, %rax
    jmp .Lsearch

.Lfound:
    # Store result
    movq %r11, (%r8)

    # Advance pointers and decrement count
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Lkey_loop

.Lreturn:
    ret
    .size lower_bound, .-lower_bound
