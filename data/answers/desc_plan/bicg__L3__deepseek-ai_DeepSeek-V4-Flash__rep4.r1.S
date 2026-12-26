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
 *
 * A is an n x m matrix stored row-major: element (i,j) is A[i*m + j].
 * s and p have m elements; q and r have n elements.
 */

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8,  %rbx          # q
    movq %r9,  %rsi          # p
    movq 48(%rsp), %r8       # r (after 5 pushes, original stack slot is at 8+40=48)

    # Initialize s[j] = 0 for j = 0 .. m-1
    xorl %eax, %eax
    testq %r12, %r12
    jle .s_init_done
.s_init_loop:
    movq $0, (%r15,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .s_init_loop
.s_init_done:

    # Main loop over rows i = 0 .. n-1
    xorl %r11d, %r11d        # i = 0
.row_loop:
    cmpq %r13, %r11
    jge .row_loop_done

    # row pointer = A + i*m*8
    movq %r14, %rdi
    imulq %r12, %r11
    leaq (%rdi,%r11,8), %rdi # row = A + i*m*8
    # restore original r11 (we clobbered it); keep i in a different register
    # Actually, better: keep i in r10 instead
    # Since we already started, we'll recompute i from the stored value
    # but r11 is now i*m. Let's save original i elsewhere.
    # Instead: use r9 for i (available after setting up pointers)
    # We already set r9? No, we used r9 for p initially but then set to r.
    # Let's use r10 for i.

    # We'll redo with r10 as i
    # (We are already in the middle; but we'll just use r11 knowing it's i*m)
    # Actually, let's start over properly with a clean structure.

    # For clarity, we'll use:
    # r10 = outer loop counter (i)
    # r11 = temporary for row pointer computation

    # Reinitialize
    xorl %r10d, %r10d
    jmp .outer_start

.outer_start:
    cmpq %r13, %r10
    jge .row_loop_done

    # row pointer = A + i*m*8
    movq %r14, %rdi
    movq %r12, %r11
    imulq %r10, %r11
    leaq (%rdi,%r11,8), %rdi # row = A + i*m*8

    # q[i] = 0.0
    movsd (%rbx,%r10,8), %xmm0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%r10,8)

    # r_i = r[i]
    movsd (%r8,%r10,8), %xmm5   # r_i (scalar)
    # Broadcast r_i into all lanes of xmm5
    vbroadcastsd %xmm5, %ymm5   # ymm5 = [r_i, r_i, r_i, r_i]

    # Inner loop over j = 0 .. m-1 (vector + scalar)
    xorl %eax, %eax             # j = 0
    movq %r12, %rcx
    andq $-4, %rcx              # rcx = m & ~3  (largest multiple of 4)

    # Vector accumulator for q[i] (we'll sum later)
    vxorps %ymm6, %ymm6, %ymm6

    # Vector loop: for j = 0; j < m4; j += 4
    xorl %edx, %edx             # jj = 0
.vec_loop:
    cmpq %rcx, %rdx
    jge .vec_loop_done

    # Load p[j..j+3] → ymm0
    vmovupd (%rsi,%rdx,8), %ymm0

    # Load row[j..j+3] → ymm1
    vmovupd (%rdi,%rdx,8), %ymm1

    # For q[i]: accumulate dot product
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm6, %ymm6

    # For s: s[j..j+3] += row[j..j+3] * r_i
    vmulpd %ymm1, %ymm5, %ymm3
    vmovupd (%r15,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rdx,8)

    addq $4, %rdx
    jmp .vec_loop

.vec_loop_done:

    # Horizontal sum ymm6 to get q[i] scalar
    vperm2f128 $1, %ymm6, %ymm6, %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vhaddpd %ymm7, %ymm7, %ymm7
    vmovsd %xmm7, (%rbx,%r10,8)   # store q[i]

    # Scalar tail: for j = m4 .. m-1
    movq %rcx, %rax             # j = m4
.tail_loop:
    cmpq %r12, %rax
    jge .tail_done

    # q[i] += row[j] * p[j]
    movsd (%rdi,%rax,8), %xmm0
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rbx,%r10,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rbx,%r10,8)

    # s[j] += row[j] * r_i
    movsd (%rdi,%rax,8), %xmm0
    movsd (%r8,%r10,8), %xmm1     # r_i
    mulsd %xmm1, %xmm0
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax,8)

    incq %rax
    jmp .tail_loop
.tail_done:

    incq %r10                  # i++
    jmp .outer_start
.row_loop_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size bicg, .-bicg
