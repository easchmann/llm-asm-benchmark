    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # stack: r = 8(%rsp) at entry

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    
    # Save arguments in callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # s
    movq %r8, %rbx         # q
    movq %r9, %rbp         # p (now rbp is available after pushing)
    
    # r is at 48(%rbp) due to: rbp, rbx, r12, r13, r14, r15, r10 = 7 regs = 56
    # Actually: after pushq %rbp, movq %rsp,%rbp, then 6 more pushes
    # So [rbp] = old rbp, [rbp+8] = ret addr, [rbp+16] = 1st pushed (rbx),
    # [rbp+24] = r12, [rbp+32] = r13, [rbp+40] = r14, [rbp+48] = r15,
    # [rbp+56] = r10, [rbp+64] = r (original 8(%rsp))
    movq 64(%rbp), %r10   # r

    # Initialize s to zero
    movq %r12, %rcx       # m elements
    movq %r15, %rdi       # s
    xorl %eax, %eax
    xorl %esi, %esi
    rep stosq

    # For each row i (0..n-1):
    xorl %r8d, %r8d        # i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jge .Ldone

    # Compute row offset = i * m
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9   # A_row = A + i*m*8 (doubles)

    # Compute q[i] = sum over j of A[i][j] * p[j]
    xorps %xmm0, %xmm0      # sum = 0.0
    xorl %r11d, %r11d       # j = 0
.Lq_loop:
    cmpq %r12, %r11
    jge .Lq_done
    
    movsd (%r9,%r11,8), %xmm1   # A[i][j]
    movq %rbp, %rax             # p
    movsd (%rax,%r11,8), %xmm2   # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r11
    jmp .Lq_loop
.Lq_done:
    movq %rbx, %rax
    movsd %xmm0, (%rax,%r8,8)   # q[i] = sum

    # Now update s[j] += r[i] * A[i][j] for all j
    movq 64(%rbp), %r10    # r
    movsd (%r10,%r8,8), %xmm3   # r[i]
    xorl %r11d, %r11d       # j = 0
.Ls_loop:
    cmpq %r12, %r11
    jge .Ls_done
    
    movsd (%r9,%r11,8), %xmm1   # A[i][j]
    mulsd %xmm3, %xmm1          # r[i]*A[i][j]
    movq %r15, %rax
    movsd (%rax,%r11,8), %xmm2  # s[j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax,%r11,8)  # s[j] = s[j] + ...

    incq %r11
    jmp .Ls_loop
.Ls_done:

    incq %r8
    jmp .Lrow_loop

.Ldone:
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
