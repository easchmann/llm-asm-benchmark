/* lower_bound: for each key, find first index in sorted where sorted[i] >= key */
.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    // Move arguments to callee-saved (or stable) registers
    movq %rdi, %r14         // r14 = n
    movq %rsi, %r13         // r13 = sorted base

    // rcx = keys pointer, r8 = idx pointer, rdx = q (loop counter)

.Lloop:
    testq %rdx, %rdx
    jz .Ldone

    // Load current key
    movq (%rcx), %rax       // rax = key

    // Binary search: lo = r10, hi = r11
    xorl %r10d, %r10d       // lo = 0
    movq %r14, %r11         // hi = n

    // while (lo < hi)
    cmpq %r11, %r10
    jge .Lstore

.Lsearch:
    // mid = lo + (hi - lo) / 2
    movq %r11, %r12
    subq %r10, %r12         // r12 = hi - lo
    shrq $1, %r12           // r12 = (hi - lo) / 2
    addq %r10, %r12         // r12 = mid

    // Load sorted[mid]
    movq (%r13,%r12,8), %rbx

    // if (sorted[mid] < key) then lo = mid+1 else hi = mid
    cmpq %rbx, %rax         // key - sorted[mid]
    jg .Lless               // if key > sorted[mid] -> sorted[mid] < key
    movq %r12, %r11         // hi = mid
    jmp .Lcheck

.Lless:
    leaq 1(%r12), %r10      // lo = mid + 1

.Lcheck:
    cmpq %r11, %r10
    jl .Lsearch

.Lstore:
    // Store result index
    movq %r10, (%r8)

    // Advance pointers and decrement loop counter
    addq $8, %rcx           // keys++
    addq $8, %r8            // idx++
    decq %rdx               // q--
    jmp .Lloop

.Ldone:
    // Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
