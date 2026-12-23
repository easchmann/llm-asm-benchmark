    .text
    .p2align 4
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # SysV: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    #
    # Each key is sought with a branchless binary search.  hi is started at
    # n-1 (not n): then mid = (lo+hi)>>1 is always in [0,n-1], so every load
    # stays inside the array, yet running exactly floor(log2(n))+1 levels
    # unconditionally still yields the exact lower bound (the result n is
    # produced correctly when the key exceeds every element).
    # Six independent searches are interleaved so that the loads of
    # sorted[mid] overlap.
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $88, %rsp

    # frame:
    #   0(rsp) : running keys pointer
    #   8(rsp) : running idx  pointer
    #  16(rsp) : keys still to do
    #  24(rsp) : number of search levels (32-bit)
    #  28(rsp) : current level counter (32-bit)
    #  32..72  : six slots holding the current batch of keys
    #  80(rsp) : n-1 (initial hi)
    movq   %rcx, 0(%rsp)          # keys pointer
    movq   %r8,  8(%rsp)          # idx pointer
    movq   %rdx, 16(%rsp)         # q
    movq   %rdi, %rax
    bsrq   %rax, %rax             # floor(log2(n))   (n >= 1)
    incq   %rax                   # levels = floor(log2(n)) + 1
    movl   %eax, 24(%rsp)
    decq   %rdi
    movq   %rdi, 80(%rsp)         # n-1
    # %rsi holds the base of sorted[] for the whole routine

.Lbatch_loop:
    cmpq   $6, 16(%rsp)
    jb     .Ltail

    # copy the next six keys into the stack slots
    movq   0(%rsp), %rax
    movq   0(%rax),  %rdx
    movq   %rdx, 32(%rsp)
    movq   8(%rax),  %rdx
    movq   %rdx, 40(%rsp)
    movq   16(%rax), %rdx
    movq   %rdx, 48(%rsp)
    movq   24(%rax), %rdx
    movq   %rdx, 56(%rsp)
    movq   32(%rax), %rdx
    movq   %rdx, 64(%rsp)
    movq   40(%rax), %rdx
    movq   %rdx, 72(%rsp)

    # lo = 0 for all six chains
    xorq   %r12, %r12             # lo0
    xorq   %r14, %r14             # lo1
    xorq   %r8,  %r8              # lo2
    xorq   %r10, %r10             # lo3
    xorq   %rax, %rax             # lo4
    xorq   %rbx, %rbx             # lo5
    # hi = n-1 for all six chains
    movq   80(%rsp), %rdx
    movq   %rdx, %r13             # hi0
    movq   %rdx, %r15             # hi1
    movq   %rdx, %r9              # hi2
    movq   %rdx, %r11             # hi3
    movq   %rdx, %rcx             # hi4
    movq   %rdx, %rbp             # hi5
    movl   24(%rsp), %edx
    movl   %edx, 28(%rsp)

.Llevel:
    # ---- chain 0 : lo=r12, hi=r13, key=32(rsp) ------------------
    leaq   (%r12,%r13), %rdi
    shrq   $1, %rdi
    movq   32(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)    # flags = sorted[mid] - key
    cmovge %rdi, %r13             # hi = mid
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %r12             # lo = mid+1

    # ---- chain 1 : lo=r14, hi=r15, key=40(rsp) ------------------
    leaq   (%r14,%r15), %rdi
    shrq   $1, %rdi
    movq   40(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)
    cmovge %rdi, %r15
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %r14

    # ---- chain 2 : lo=r8, hi=r9, key=48(rsp) --------------------
    leaq   (%r8,%r9), %rdi
    shrq   $1, %rdi
    movq   48(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)
    cmovge %rdi, %r9
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %r8

    # ---- chain 3 : lo=r10, hi=r11, key=56(rsp) ------------------
    leaq   (%r10,%r11), %rdi
    shrq   $1, %rdi
    movq   56(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)
    cmovge %rdi, %r11
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %r10

    # ---- chain 4 : lo=rax, hi=rcx, key=64(rsp) -----------------
    leaq   (%rax,%rcx), %rdi
    shrq   $1, %rdi
    movq   64(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)
    cmovge %rdi, %rcx
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %rax

    # ---- chain 5 : lo=rbx, hi=rbp, key=72(rsp) -----------------
    leaq   (%rbx,%rbp), %rdi
    shrq   $1, %rdi
    movq   72(%rsp), %rdx
    cmpq   %rdx, (%rsi,%rdi,8)
    cmovge %rdi, %rbp
    leaq   1(%rdi), %rdi
    cmovl  %rdi, %rbx

    subl   $1, 28(%rsp)
    jnz    .Llevel

    # results are the final lo values
    movq   8(%rsp), %rdx
    movq   %r12, 0(%rdx)
    movq   %r14, 8(%rdx)
    movq   %r8,  16(%rdx)
    movq   %r10, 24(%rdx)
    movq   %rax, 32(%rdx)
    movq   %rbx, 40(%rdx)

    addq   $48, 0(%rsp)          # keys += 6
    addq   $48, 8(%rsp)          # idx  += 6
    subq   $6, 16(%rsp)          # q    -= 6
    jmp    .Lbatch_loop

.Ltail:
    cmpq   $0, 16(%rsp)
    jle    .Ldone

.Ltail_loop:
    movq   0(%rsp), %rax
    movq   (%rax), %rdx          # key
    xorq   %r8,   %r8            # lo = 0
    movq   80(%rsp), %r9         # hi = n-1
    movl   24(%rsp), %eax        # level count

.Ltail_level:
    leaq   (%r8,%r9), %r10
    shrq   $1, %r10
    cmpq   %rdx, (%rsi,%r10,8)
    cmovge %r10, %r9
    leaq   1(%r10), %r10
    cmovl  %r10, %r8
    decl   %eax
    jnz    .Ltail_level

    movq   8(%rsp), %rax
    movq   %r8, (%rax)
    addq   $8, 0(%rsp)
    addq   $8, 8(%rsp)
    decq   16(%rsp)
    jnz    .Ltail_loop

.Ldone:
    addq   $88, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size lower_bound, .-lower_bound
