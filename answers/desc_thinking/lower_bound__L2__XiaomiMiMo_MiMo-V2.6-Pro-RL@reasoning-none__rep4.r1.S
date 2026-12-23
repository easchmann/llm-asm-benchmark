.globl lower_bound
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12        // r12 = sorted
    movq %rdi, %r13        // r13 = n
    movq %rdx, %r14        // r14 = q
    movq %rcx, %r15        // r15 = keys
    movq %r8, %rbp         // rbp = idx

    xorl %ebx, %ebx        // rbx = t (loop counter)

.Louter:
    cmpq %r14, %rbx
    jge .Lepilogue

    // key = keys[t]
    movq (%r15, %rbx, 8), %rax   // rax = key

    // binary search: lo=r8_lo (use r10), hi=r9
    xorl %r10d, %r10d      // lo = 0
    movq %r13, %r9         // hi = n

.Lbin:
    cmpq %r10, %r9
    jle .Lstore            // lo >= hi, done
    movq %r10, %r11
    addq %r9, %r11
    shrq $1, %r11          // mid = (lo+hi)/2
    cmpq (%r12, %r11, 8), %rax
    jle .Lhi2              // sorted[mid] <= key -> wait, we want sorted[mid] < key -> lo = mid+1
                           // so if sorted[mid] < key, go to hi2? Let me fix logic:
                           // if sorted[mid] < key: lo = mid+1
                           // else (sorted[mid] >= key): hi = mid
    // sorted[mid] >= key -> hi = mid
    movq %r11, %r9
    jmp .Lbin
.Lhi2:
    // sorted[mid] < key -> lo = mid + 1
    leaq 1(%r11), %r10
    jmp .Lbin

.Lstore:
    movq %r10, (%rbp, %rbx, 8)   // idx[t] = lo
    incq %rbx
    jmp .Louter

.Lepilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
