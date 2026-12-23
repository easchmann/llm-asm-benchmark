    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Preserve callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Quick check: if n == 0, fill idx with 0 and return
    testq   %rdi, %rdi
    jnz     .Lmain_loop
    xorl    %eax, %eax
.Lfill_zero:
    movq    %rax, (%r8,%rdx,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lfill_zero
    jmp     .Lexit

.Lmain_loop:
    xorl    %r15d, %r15d          // t = 0 (index in keys)

.Lloop_t:
    cmpq    %rdx, %r15
    jge     .Lexit

    movq    (%rcx,%r15,8), %rbx   // key = keys[t]

    // Binary search in sorted[0..n-1]
    xorl    %r12d, %r12d          // low = 0
    movq    %rdi, %r13            // high = n

.Lbsearch:
    cmpq    %r13, %r12
    jge     .Lfound

    movq    %r12, %rax
    addq    %r13, %rax
    shrq    %rax                  // mid = (low + high) >> 1

    movq    (%rsi,%rax,8), %rcx_tmp
    cmpq    %rbx, %rcx_tmp
    jge     .Lgo_left
    leaq    1(%rax), %r12         // low = mid+1
    jmp     .Lbsearch
.Lgo_left:
    movq    %rax, %r13            // high = mid
    jmp     .Lbsearch

.Lfound:
    movq    %r12, (%r8,%r15,8)    // idx[t] = low
    incq    %r15
    jmp     .Lloop_t

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
