.text
.globl lower_bound
.type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// Arguments:
//   rdi = n
//   rsi = sorted
//   rdx = q
//   rcx = keys
//   r8  = idx

lower_bound:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq   %rdi, %rbx          // n
    movq   %rsi, %r12          // sorted
    movq   %rdx, %r13          // q
    movq   %rcx, %r14          // keys
    movq   %r8,  %r15          // idx

    xorl   %ebp, %ebp          // t = 0

.Lloop_t:
    cmpq   %r13, %rbp
    jge    .Ldone              // if (t >= q) goto done

    // key = keys[t]
    movq   0(%r14, %rbp, 8), %r10

    // Binary search: lo = 0, hi = n
    xorl   %eax, %eax          // lo = 0
    movq   %rbx, %rdx          // hi = n

.Lsearch_loop:
    cmpq   %rax, %rdx
    jle    .Lsearch_done       // if (lo >= hi) exit

    // mid = lo + (hi - lo) / 2
    movq   %rdx, %rcx
    subq   %rax, %rcx
    shrq   %rcx
    addq   %rax, %rcx          // rcx = mid

    // Compare sorted[mid] with key
    cmpq   %r10, 0(%r12, %rcx, 8)
    jge    .Lelse_branch       // if sorted[mid] >= key -> else

    // sorted[mid] < key: lo = mid + 1
    leaq   1(%rcx), %rax
    jmp    .Lsearch_loop

.Lelse_branch:
    movq   %rcx, %rdx          // hi = mid
    jmp    .Lsearch_loop

.Lsearch_done:
    // idx[t] = lo
    movq   %rax, 0(%r15, %rbp, 8)

    incq   %rbp                // t++
    jmp    .Lloop_t

.Ldone:
    // Restore callee-saved registers
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.size lower_bound, .-lower_bound
