.section .text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    // Save callee-saved registers we modify: rbx (q), r12 (temporary)
    pushq %rbx
    pushq %r12

    // Arguments per System V AMD64 ABI:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq %rdx, %rbx        // rbx = q (loop counter)
    xorq %r9, %r9          // r9 = t = 0
    testq %rbx, %rbx
    jz .Ldone              // q == 0 (not expected per spec, but safe)

.Lloop_keys:
    // Load current key: keys[t]
    movq (%rcx,%r9,8), %rdx    // rdx = key

    // Binary search for this key
    xorq %r10, %r10       // low = 0
    movq %rdi, %r11       // high = n
    cmpq %r10, %r11
    jge .Lstore_result    // if n == 0 (not possible per spec)

.Lbs_loop:
    // mid = low + (high - low) / 2  (avoids overflow)
    movq %r11, %rax
    subq %r10, %rax
    shrq %rax
    addq %r10, %rax       // rax = mid

    // Load sorted[mid]
    movq (%rsi,%rax,8), %r12

    // Compare sorted[mid] with key (signed comparison)
    cmpq %rdx, %r12
    jl .Lless             // if sorted[mid] < key

    // sorted[mid] >= key: high = mid
    movq %rax, %r11
    jmp .Lcheck_loop

.Lless:
    // sorted[mid] < key: low = mid + 1
    leaq 1(%rax), %r10

.Lcheck_loop:
    cmpq %r10, %r11
    jl .Lbs_loop

.Lstore_result:
    // Store result: idx[t] = low
    movq %r10, (%r8,%r9,8)

    // Next key
    incq %r9
    decq %rbx
    jnz .Lloop_keys

.Ldone:
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
