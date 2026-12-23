/*
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * System V AMD64 calling convention:
 *   %rdi = m
 *   %rsi = n
 *   %rdx = A
 *   %rcx = s
 *   %r8  = q
 *   %r9  = p
 *   (%rsp + 8) = r
 *
 * Computes:
 *   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]   for i = 0..n-1
 *   s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]   for j = 0..m-1
 *
 * A is n x m, row-major. A[i*m + j] is at offset (i*m + j)*8 from A.
 */

.text
.globl bicg
.type bicg, @function

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Load arguments into registers
    movq    %rdi,  %rbx     # rbx = m
    movq    %rsi,  %r12     # r12 = n
    movq    %rdx,  %r13     # r13 = A
    movq    %rcx,  %r14     # r14 = s
    movq    %r8,   %r15     # r15 = q
    movq    %r9,   %rbp     # rbp = p
    movq    48(%rsp), %rsi  # rsi = r (7th arg, at [rsp+8] before pushes; after 6 pushes, offset is 48)

    # ============================================
    # Part 1: Compute q = A * p
    # q[i] = dot product of row i of A with vector p
    # ============================================
    testq   %r12, %r12
    je      .Lq_done

    # r15 currently points to q[0], will be incremented as we go
    # We'll use a counter for i (0 to n-1)
    movq    $0, %rax         # rax = i

.Lq_outer:
    # Accumulator for this row's dot product
    vxorpd  %xmm0, %xmm0, %xmm0

    # Compute base address of row i: A + i * m * 8
    movq    %rax, %rcx
    imulq   %rbx, %rcx       # rcx = i * m
    shlq    $3, %rcx         # rcx = i * m * 8
    leaq    (%r13, %rcx), %rdx  # rdx = A + i*m*8 (start of row i)

    movq    %rbp, %rcx       # rcx = pointer to p (start)
    movq    %rbx, %r11       # r11 = m (inner loop counter)

.Lq_inner:
    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     .Lq_inner

    # Store result in q[i]
    movsd   %xmm0, (%r15)

    # Advance to next row
    addq    $8, %r15         # q pointer advances
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Lq_outer

.Lq_done:

    # ============================================
    # Part 2: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # ============================================
    testq   %rbx, %rbx
    je      .Ls_done

    # r14 points to s[0]
    # rsi points to r[0]
    movq    $0, %rax         # rax = j (outer loop counter, 0 to m-1)

.Ls_outer:
    # For this column j = rax, compute s[j]
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator

    # inner loop over i from 0 to n-1
    movq    $0, %rcx           # rcx = i (inner loop index)
    movq    %rsi, %r8          # r8 = pointer to r[i]
    movq    %r12, %r11         # r11 = n (inner loop counter)
    movq    %rax, %rdx         # rdx = j (fixed for this outer iteration)

.Ls_inner:
    # Compute A[i*m + j]
    # offset = (i * m + j) * 8
    movq    %rcx, %rax
    imulq   %rbx, %rax         # rax = i * m
    addq    %rdx, %rax         # rax = i * m + j
    shlq    $3, %rax           # rax = (i*m + j) * 8
    leaq    (%r13, %rax), %rax # rax = address of A[i*m + j]

    movsd   (%rax), %xmm1      # A[i*m + j]
    movsd   (%r8), %xmm2       # r[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %r8            # r pointer advances
    addq    $1, %rcx
    decq    %r11
    jnz     .Ls_inner

    # Store s[j]
    movsd   %xmm0, (%r14)
    addq    $8, %r14           # s pointer advances

    addq    $1, %rax           # j advances
    cmpq    %rbx, %rax
    jl      .Ls_outer

.Ls_done:

    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size bicg, .-bicg
