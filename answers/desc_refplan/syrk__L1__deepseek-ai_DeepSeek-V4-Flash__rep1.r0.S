.globl syrk
.section .text

syrk:
    pushq %rbx
    vzeroupper

    # Save alpha and beta in xmm8, xmm9 (non-volatile? no, use stack if needed)
    # Better: keep alpha/beta in ymm14/ymm15? But plan says use xmm0/xmm1.
    # We'll keep them as is, but need to avoid clobbering across calls. We don't call.

    # rdi = n, rsi = m, rdx = C, rcx = A
    # Save m & -4 in rbx (callee-saved)
    movq %rsi, %rbx
    andq $-4, %rbx       # rbx = m & ~3 (vector length multiple-of-4 count)

    # r9 = C row pointer (current row i)
    movq %rdx, %r9
    # r8 = A row i pointer
    movq %rcx, %r8

    xorl %r12d, %r12d    # i = 0 (use r12 as i, callee-saved, push/pop)

    # We'll need to push r12, r13 etc. Let's do that:
    pushq %r12
    pushq %r13
    pushq %r14

    # r13 = n (used for C stride)
    movq %rdi, %r13

    # r14 = m (for stride)
    movq %rsi, %r14

.Lrow_loop:
    cmpq %r13, %r12
    jge .Ldone

    # For each i, reset j pointer to A (row 0)
    movq %rcx, %r10       # r10 = A (row j = 0)

    # j = 0
    xorl %r11d, %r11d

.Lcol_loop:
    cmpq %r12, %r11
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
    cmpq %r14, %rax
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
    imulq $8, %r14, %rdx
    addq %rdx, %r10
    xorl %edx, %edx              # clear rdx? we don't need it more
    incq %r11
    jmp .Lcol_loop

.Lnext_row:
    # advance r9 by n*8
    imulq $8, %r13, %rdx
    addq %rdx, %r9
    # advance r8 by m*8
    imulq $8, %r14, %rdx
    addq %rdx, %r8
    incq %r12
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
