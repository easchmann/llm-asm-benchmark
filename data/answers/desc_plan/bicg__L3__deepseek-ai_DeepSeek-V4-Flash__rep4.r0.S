    .text
    .globl bicg
    .type bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   s = A^T * r
 *   q = A * p
 */

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8,  %rbx          # q
    movq %r9,  %rsi          # p (temporary, later fixed)

    # Load r from stack: at 8(%rsp) after we pushed 5 regs
    movq 48(%rsp), %r9       # r

    # We'll need p in %rsi; adjust
    movq %rsi, %rsi          # p is already in %rsi (original r9)
    movq %r9, %r8            # r now in %r8

    # Compute byte strides:
    # m in %r12, n in %r13, A in %r14, s in %r15, q in %rbx,
    # p in %rsi, r in %r8

    # Initialize s[j] = 0 for j = 0 .. m-1
    xorl %eax, %eax          # index i (for s init)
    testq %r12, %r12
    jle .s_init_done         # if m <= 0 skip (shouldn't happen but safe)

.s_init_loop:
    movq $0, (%r15,%rax,8)   # s[rax] = 0
    incq %rax
    cmpq %r12, %rax
    jl .s_init_loop
.s_init_done:

    # Main loop over rows i = 0 .. n-1
    xorl %r10d, %r10d        # i = 0 (row counter)
.row_loop:
    cmpq %r13, %r10
    jge .row_loop_done

    # row pointer = A + i*m*8
    movq %r14, %rdi          # base A
    imulq %r12, %r10         # i*m  (will fix after using)
    leaq (%rdi,%r10,8), %rdi # row = A + i*m*8  (but we clobbered r10)
    # restore i in r10
    movq %r10, %r10          # ??? we lost i; we need it again
    # Actually we must be careful. Let's recompute i.
    # We had i in r10, clobbered by imulq? No, imulq %r12, %r10 computes r10 = r10*r12 and overwrites r10.
    # Better: keep i in a separate reg.

    # We'll use r11 for i instead.
    xorl %r11d, %r11d        # i = 0
.row_loop:
    cmpq %r13, %r11
    jge .row_loop_done

    # row pointer = A + i*m*8
    movq %r14, %rdi
    imulq %r12, %r11
    leaq (%rdi,%r11,8), %rdi # row = A + i*m*8

    # q[i] = 0.0
    movsd $0.0, %xmm0
    movsd %xmm0, (%rbx,%r11,8)

    # r_i = r[i]
    movsd (%r8,%r11,8), %xmm5   # r_i (scalar)
    # Broadcast r_i into all lanes of xmm5 (for vector ops)
    vbroadcastsd %xmm5, %ymm5   # ymm5 = [r_i, r_i, r_i, r_i]

    # Inner loop over j = 0 .. m-1 (vector + scalar)
    xorl %eax, %eax             # j = 0 (column index)
    movq %r12, %rcx
    andq $-4, %rcx              # rcx = m & ~3  (largest multiple of 4)

    # Vector loop: for j = 0; j < m4; j += 4
    xorl %edx, %edx             # jj = 0
.vec_loop:
    cmpq %rcx, %rdx
    jge .vec_loop_done

    # Load p[j..j+3] → ymm0
    vmovupd (%rsi,%rdx,8), %ymm0

    # Load row[j..j+3] (row is in %rdi) → ymm1
    vmovupd (%rdi,%rdx,8), %ymm1

    # For q[i]: accumulate dot product: q[i] += p[j]*row[j] + ...
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0   # hmm we need a separate accumulator.
    # We'll maintain accumulator for q[i] in ymm6.
    vaddpd %ymm2, %ymm6, %ymm6

    # For s: s[j..j+3] += row[j..j+3] * r_i
    vmulpd %ymm1, %ymm5, %ymm3
    # Load current s[j..j+3]
    vmovupd (%r15,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rdx,8)   # store back

    addq $4, %rdx
    jmp .vec_loop

.vec_loop_done:

    # After vector loop, horizontal sum ymm6 to get q[i] scalar
    vmovapd %ymm6, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, (%rbx,%r11,8)   # store q[i]

    # Scalar tail: for j = m4 .. m-1
    movq %rcx, %rax             # j = m4
.tail_loop:
    cmpq %r12, %rax
    jge .tail_done

    # Load row[j]
    movsd (%rdi,%rax,8), %xmm0
    # Load p[j]
    movsd (%rsi,%rax,8), %xmm1
    # Update q[i] += row[j]*p[j]
    mulsd %xmm1, %xmm0
    movsd (%rbx,%r11,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rbx,%r11,8)

    # Update s[j] += row[j]*r_i
    movsd (%rdi,%rax,8), %xmm0   # reload row[j] (since we clobbered)
    movsd (%r8,%r11,8), %xmm1    # r_i
    mulsd %xmm1, %xmm0
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax,8)

    incq %rax
    jmp .tail_loop
.tail_done:

    incq %r11                  # i++
    jmp .row_loop
.row_loop_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
