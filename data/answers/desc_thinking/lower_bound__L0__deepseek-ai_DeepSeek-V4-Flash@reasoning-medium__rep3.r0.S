.section .text
.globl lower_bound
.type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
//   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers for the whole function
    movq %rdi, %rbx    // n
    movq %rsi, %r12    // sorted
    movq %rdx, %r13    // q
    movq %rcx, %r14    // keys
    movq %r8, %r15     // idx

    // If q == 0, nothing to do
    testq %r13, %r13
    jz  .L_done

.L_loop:
    // Load current key
    movq (%r14), %r9   // key = keys[t]

    // Binary search: lo = 0, hi = n
    xorl %eax, %eax    // lo = 0
    movq %rbx, %rdx    // hi = n

.L_binloop:
    cmpq %rdx, %rax
    jge .L_bin_end

    // mid = lo + (hi - lo) / 2
    movq %rdx, %rcx
    subq %rax, %rcx
    shrq %rcx
    addq %rax, %rcx

    // Compare sorted[mid] with key
    movq (%r12,%rcx,8), %rsi   // rsi = sorted[mid]

    cmpq %r9, %rsi
    leaq 1(%rcx), %r8          // r8 = mid + 1 (potential new lo)
    cmovl %r8, %rax            // if sorted[mid] < key, lo = mid+1
    cmovge %rcx, %rdx          // if sorted[mid] >= key, hi = mid
    jmp .L_binloop

.L_bin_end:
    // Store result: idx[t] = lo
    movq %rax, (%r15)

    // Advance pointers and decrement q
    addq $8, %r14
    addq $8, %r15
    decq %r13
    jnz .L_loop

.L_done:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
