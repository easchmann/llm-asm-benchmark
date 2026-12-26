    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  # q <= 0: nothing to do
    testq   %rdi, %rdi
    jg      .Lsetup

    # n <= 0: every answer is 0 (clamped), fill idx with zeros
    xorl    %eax, %eax
.Lzero_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %rdx
    jne     .Lzero_loop
    jmp     .Ldone

.Lsetup:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rsi, %r12              # r12 = sorted (array base, immutable)
    xorl    %r13d, %r13d            # r13 = query index t = 0

.Lquery:
    movq    (%rcx,%r13,8), %r9      # r9  = key = keys[t]
    movq    %r12, %rax              # rax = base pointer
    movq    %rdi, %r10              # r10 = len = n

    # ---- branchless partition-point loop ----
    # invariant: answer lies in [base, base+len]
.Lsearch:
    movq    %r10, %r11
    shrq    $1, %r11                # half = len >> 1
    leaq    (%rax,%r11,8), %rbx     # probe = base + half
    movq    (%rbx), %rbp            # sorted[probe]
    leaq    8(%rbx), %rbx           # candidate new base = probe + 1
    movq    %r10, %rsi
    subq    %r11, %rsi
    decq    %rsi                    # candidate new len = len - half - 1
    cmpq    %r9, %rbp               # sorted[probe] < key ?
    cmovl   %rbx, %rax              #   yes: base = probe + 1
    cmovl   %rsi, %r11              #   yes: len  = len - half - 1
    movq    %r11, %r10              #   no : len  = half
    testq   %r10, %r10
    jne     .Lsearch

    # result index = (base - sorted) / 8
    subq    %r12, %rax
    sarq    $3, %rax
    movq    %rax, (%r8,%r13,8)

    incq    %r13
    cmpq    %rdx, %r13
    jb      .Lquery

    movq    %r12, %rsi              # restore rsi (not required, but tidy)
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
