/* lower_bound: for each key, find first index where sorted[index] >= key */
    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Store constants in callee-saved regs (safe to modify later)
    movq %rsi, %r9           // r9 = sorted base
    movq %rdx, %r13           // r13 = n (preserved)
    movq %rcx, %r14           // r14 = keys base
    movq %r8, %r15            // r15 = idx base

    xorl %r10d, %r10d         // r10 = t = 0
.Louter_loop:
    cmpq %r13, %r10           // if t >= q?  (q in rdx)
    jge .Ldone                // note: r13 holds n; q in %rdx still intact

    // Load key[t]
    movq (%r14,%r10,8), %rbx  // rbx = keys[t]

    // Binary search: lo=0, hi=n
    xorl %r12d, %r12d         // lo = 0
    movq %r13, %rdi           // hi = n (rdi as temp)

.Lwhile_big:
    // if (hi - lo) > 4, do vector step
    movq %rdi, %rax
    subq %r12, %rax
    cmpq $4, %rax
    jle .Lscalar_finish

    // mid = lo + (hi - lo)/2  (use rax for (hi-lo))
    shrq $1, %rax
    addq %r12, %rax            // rax = mid

    // Load 4 longs from sorted[mid] (safe: interval > 4 so mid+4 <= n)
    vmovdqu (%r9,%rax,8), %ymm0
    vpbroadcastq %rbx, %ymm1   // broadcast key

    // Compare key > sorted[i]? (signed)
    vpcmpgtq %ymm0, %ymm1, %ymm2  // ymm2 = 1 where key > val

    vmovmskpd %ymm2, %ecx      // 4-bit mask: bit i set if sorted[mid+i] < key
    testl %ecx, %ecx
    jz .Lall_ge                // no element less -> hi = mid
    cmpl $15, %ecx
    je .Lall_lt                // all 4 less -> lo = mid+4

    // Mixed: find first index >= key
    // count = popcount(mask)
    popcntl %ecx, %edx         // edx = number of less elems
    addq %rdx, %r12            // lo += count  (since all less are before first >=)
    movq %rax, %rdi            // hi = mid + count? Actually need hi = mid+count? 
    // But we know: elements before lo are all <, so new lo=mid+count, new hi = mid+count? 
    // Actually careful: in vector search we can set lo=mid+count and hi=mid+count+1? 
    // Simpler: just adjust lo by count and set hi to lo (since we know exact position)
    // But we don't know exactly that: only that sorted[mid+count] >= key,
    // and sorted[mid+count-1] < key (if count>0).
    // So we can set lo=mid+count and hi=mid+count+1? But that might be > n? 
    // Since interval >4 and mid is at least lo, mid+count < mid+4 <= hi, so safe.
    // Let's set:
    //   lo = mid + count
    //   hi = mid + count + 1
    leaq 1(%rax,%rdx), %rdi    // hi = mid+count+1
    addq %rdx, %r12            // lo = mid+count
    jmp .Lwhile_big

.Lall_ge:
    movq %rax, %rdi            // hi = mid
    jmp .Lwhile_big

.Lall_lt:
    leaq 4(%rax), %r12         // lo = mid+4
    jmp .Lwhile_big

.Lscalar_finish:
    // Scalar loop: lo in r12, hi in rdi
.Lscalar_loop:
    cmpq %rdi, %r12
    jge .Lstore_result
    movq %rdi, %rax
    subq %r12, %rax
    shrq $1, %rax
    addq %r12, %rax            // mid
    movq (%r9,%rax,8), %rcx
    cmpq %rbx, %rcx            // sorted[mid] < key?
    jge .Lge
    leaq 1(%rax), %r12         // lo = mid+1
    jmp .Lscalar_loop
.Lge:
    movq %rax, %rdi            // hi = mid
    jmp .Lscalar_loop

.Lstore_result:
    movq %r12, (%r15,%r10,8)   // idx[t] = lo
    incq %r10
    jmp .Louter_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
