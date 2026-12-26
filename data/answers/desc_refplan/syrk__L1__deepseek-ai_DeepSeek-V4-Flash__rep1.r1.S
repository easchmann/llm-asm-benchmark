.globl syrk
.section .text

syrk:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = n, rsi = m, rdx = C, rcx = A
    # alpha in xmm0, beta in xmm1

    # Save n, m, and m&~3 in callee-saved regs
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movq %rsi, %rbx
    andq $-4, %rbx         # rbx = m & ~3 (vector count)

    # r9 = C row pointer (current row i)
    movq %rdx, %r9
    # r8 = A row i pointer  
    movq %rcx, %r8

    xorl %ebp, %ebp        # i = 0 (rbp callee-saved, saved above)

.Lrow_loop:
    cmpq %r12, %rbp
    jge .Ldone

    # For each i, reset j pointer to A (row 0)
    movq %rcx, %r10        # r10 = A (row j = 0)

    # j = 0
    xorl %r11d, %r11d

.Lcol_loop:
    cmpq %rbp, %r11
    jg .Lnext_row

    # Compute dot product: sum_{k=0}^{m-1} A[i][k]*A[j][k]
    # r8 = row i, r10 = row j
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator zero
    xorl %eax, %eax               # k = 0
    movq %rbx, %r15               # vector count = m & -4
    testq %r15, %r15
    jz .Lscalar

.Lvector_loop:
    cmpq %r15, %rax
    jge .Lvector_done
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # horizontal reduce ymm2 to scalar in xmm2 (top/bottom)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # lower 64 bits now sum

    # add to scalar tail
.Lscalar:
    cmpq %r13, %rax
    jge .Ldot_done
    vmovsd (%r8,%rax,8), %xmm3
    vmulsd (%r10,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rax
    jmp .Lscalar

.Ldot_done:
    # d in xmm2 (scalar in low 64 bits)
    # C[i][j] = beta*C[i][j] + alpha*d
    vmovsd (%r9,%r11,8), %xmm3   # C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3   # beta*C
    vmulsd %xmm0, %xmm2, %xmm2   # alpha*d
    vaddsd %xmm3, %xmm2, %xmm2   # result
    vmovsd %xmm2, (%r9,%r11,8)

    # advance r10 by m*8
    movq %r13, %rdx
    shlq $3, %rdx                # rdx = m*8
    addq %rdx, %r10
    incq %r11
    jmp .Lcol_loop

.Lnext_row:
    # advance r9 by n*8
    movq %r12, %rdx
    shlq $3, %rdx                # rdx = n*8
    addq %rdx, %r9
    # advance r8 by m*8
    movq %r13, %rdx
    shlq $3, %rdx
    addq %rdx, %r8
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
