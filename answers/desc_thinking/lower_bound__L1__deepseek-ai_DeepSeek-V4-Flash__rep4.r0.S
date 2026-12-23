    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          // n
    movq    %rsi, %r13          // sorted
    movq    %rdx, %r14          // q
    movq    %rcx, %r15          // keys
    movq    %r8, %rbx           // idx

    xorq    %r8, %r8            // t = 0

.Lloop:
    cmpq    %r14, %r8
    jge     .Ldone

    movq    (%r15,%r8,8), %rcx  // key = keys[t]

    // Binary search: lo = rax, hi = rdx
    xorl    %eax, %eax          // lo = 0
    movq    %r12, %rdx          // hi = n

.Lbinary:
    cmpq    %rdx, %rax
    jge     .Lfound

    // mid = lo + (hi-lo)/2
    movq    %rax, %r9
    movq    %rdx, %r10
    subq    %rax, %r10          // hi-lo
    shrq    $1, %r10
    addq    %r9, %r10           // r10 = mid

    movq    (%r13,%r10,8), %r11 // sorted[mid]
    cmpq    %rcx, %r11
    jl      .Lgo_right

    // sorted[mid] >= key => hi = mid
    movq    %r10, %rdx
    jmp     .Lbinary

.Lgo_right:
    // sorted[mid] < key => lo = mid+1
    leaq    1(%r10), %rax
    jmp     .Lbinary

.Lfound:
    movq    %rax, (%rbx,%r8,8)
    incq    %r8
    jmp     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size lower_bound, .-lower_bound
