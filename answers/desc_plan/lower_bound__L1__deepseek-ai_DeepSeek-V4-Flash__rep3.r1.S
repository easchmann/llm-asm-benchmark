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

    // Save original arguments
    movq %rsi, %r9           // r9 = sorted base (preserved)
    movq %rdx, %r13           // r13 = n (preserved)
    movq %rcx, %r14           // r14 = keys base (preserved)
    movq %r8, %r15            // r15 = idx base (preserved)

    // q is in rdx, keep it in r11 for the outer loop (it's caller-saved, we'll reload it)
    // Actually rdx might get clobbered; keep q in rbx (callee-saved, we already saved it)
    movq %rdx, %rbx           // rbx = q (preserved)

    xorl %r10d, %r10d         // r10 = t = 0
.Louter_loop:
    cmpq %rbx, %r10           // if t >= q
    jge .Ldone

    // Load key[t]
    movq (%r14,%r10,8), %r11  // r11 = keys[t] (use r11 as temp)

    // Binary search: lo=0, hi=n
    xorl %r12d, %r12d         // lo = 0 (r12)
    movq %r13, %rdi           // hi = n (rdi)

.Lwhile_big:
    // if (hi - lo) > 4, do vector step
    movq %rdi, %rax
    subq %r12, %rax
    cmpq $4, %rax
    jle .Lscalar_finish

    // mid = lo + (hi - lo)/2
    shrq $1, %rax
    addq %r12, %rax            // rax = mid

    // Load 4 longs from sorted[mid] (safe since interval > 4 → mid+4 ≤ hi ≤ n)
    vmovdqu (%r9,%rax,8), %ymm0
    vpbroadcastq %r11, %ymm1   // broadcast key

    // Compare key > sorted[i]?  (signed)
    vpcmpgtq %ymm0, %ymm1, %ymm2  // ymm2 = 1 where key > val

    vmovmskpd %ymm2, %ecx      // 4-bit mask: bit i set if sorted[mid+i] < key
    testl %ecx, %ecx
    jz .Lall_ge                // no element less -> hi = mid
    cmpl $15, %ecx
    je .Lall_lt                // all 4 less -> lo = mid+4

    // Mixed: count less elements
    popcntl %ecx, %edx         // edx = count of less elements (0..3)
    addq %rdx, %r12            // lo = mid + count
    leaq 1(%rax,%rdx), %rdi    // hi = mid + count + 1
    jmp .Lwhile_big

.Lall_ge:
    movq %rax, %rdi            // hi = mid
    jmp .Lwhile_big

.Lall_lt:
    leaq 4(%rax), %r12         // lo = mid+4
    jmp .Lwhile_big

.Lscalar_finish:
    // Scalar binary search: lo in r12, hi in rdi
.Lscalar_loop:
    cmpq %rdi, %r12
    jge .Lstore_result
    movq %rdi, %rax
    subq %r12, %rax
    shrq $1, %rax
    addq %r12, %rax            // mid
    movq (%r9,%rax,8), %rcx
    cmpq %r11, %rcx            // sorted[mid] < key?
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
