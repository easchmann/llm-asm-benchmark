    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r13          # n
    movq    %rsi, %r14          # sorted
    movq    %rdx, %r15          # q
    movq    %rcx, %rbx          # keys
    movq    %r8, %r12           # idx

    testq   %r15, %r15
    jz      .Ldone

    # Handle q keys one at a time
    xorl    %eax, %eax          # key index i = 0
.Lloop:
    movq    (%rbx,%rax,8), %rdi # key = keys[i]
    
    # Binary search in sorted[0..n-1]
    xorl    %esi, %esi          # lo = 0
    movq    %r13, %rdx          # hi = n
.Lbsearch:
    cmpq    %rdx, %rsi
    jae     .Lfound
    leaq    (%rsi,%rdx), %rcx
    shrq    %rcx
    # rcx = mid
    movq    (%r14,%rcx,8), %r8
    cmpq    %r8, %rdi
    jle     .Lgo_left
    # key > sorted[mid] => lo = mid+1
    leaq    1(%rcx), %rsi
    jmp     .Lbsearch
.Lgo_left:
    # key <= sorted[mid] => hi = mid
    movq    %rcx, %rdx
    jmp     .Lbsearch
.Lfound:
    movq    %rsi, (%r12,%rax,8)   # idx[i] = result
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
