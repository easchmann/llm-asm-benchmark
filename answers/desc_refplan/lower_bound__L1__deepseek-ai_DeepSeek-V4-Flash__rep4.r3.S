    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq %r12                # save callee-saved register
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
    cmpq %r10, %r12           # compare sorted[mid] vs key  (r12 - r10)
    # If sorted[mid] < key, lo = mid+1; else hi = mid
    jl .Lset_lo               # sorted[mid] < key => lo = mid+1

    # sorted[mid] >= key => hi = mid
    movq %r9, %rax
    jmp .Lsearch

.Lset_lo:
    # sorted[mid] < key => lo = mid+1
    leaq 1(%r9), %r11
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
    popq %r12                 # restore callee-saved register
    ret
    .size lower_bound, .-lower_bound
