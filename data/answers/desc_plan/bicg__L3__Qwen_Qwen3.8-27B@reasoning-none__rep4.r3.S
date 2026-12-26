/* bicg: s = A^T * r, q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * A is n x m row-major: A[i*m + j]
 * s, p: m elements
 * q, r: n elements
 */

    .text
    .globl bicg
    .type bicg, @function
    .section .note.GNU-stack, "", @progbits

bicg:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into safe registers
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # [rsp+8+5*8] = [rsp+48] = r (after 5 pushes, original rsp+8 is now rsp+48)
    
    # Save pointers
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # s
    movq    %r9,  %r14      # p
    movq    %r8,  %rbx      # q
    movq    48(%rsp), %r15  # r

    # m = %rdi, n = %rsi

    # --- Zero out s[0..m-1] ---
    # Use a simple loop to zero s
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %r13, %rax      # rax = s pointer (scratch)
    movq    %rdi, %rcx      # rcx = m (count)
    testq   %rcx, %rcx
    jle     .Lzero_done

.Lzero_loop:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_done:

    # --- Main loop: i = 0 to n-1 ---
    xorl    %eax, %eax      # i = 0
    # Precompute m*8 for scaling? We'll use imul.

.Louter_check:
    cmpq    %rsi, %rax
    jae     .Ldone

.Louter_body:
    # row_base = A + i * m
    movq    %rax, %rcx
    imulq   %rdi, %rcx           # rcx = i * m
    leaq    (%r12, %rcx, 8), %rcx  # rcx = &A[i*m] (row base pointer)

    # r_val = r[i]
    leaq    (%r15, %rax, 8), %rdx
    movsd   (%rdx), %xmm1        # xmm1 = r[i]

    # Initialize dot product accumulator
    vpxor   %xmm0, %xmm0, %xmm0  # dot = 0

    # Inner loop over j = 0 to m-1
    # We'll process one element at a time for simplicity and correctness
    # with runtime m. For better performance we could vectorize, but
    # let's keep it correct first. Actually, let's do scalar loop.
    
    movq    %rdi, %r8            # r8 = j count = m
    testq   %r8, %r8
    je      .Linner_done

    # Pointers for inner loop
    movq    %r13, %r9            # r9 = s pointer (start)
    movq    %r14, %r10           # r10 = p pointer (start)
    # rcx = row base (already set)

.Linner_loop:
    # a = A[i*m + j] -> at (rcx, r8*8)
    leaq    (%rcx, %r8, 8), %rax
    movsd   (%rax), %xmm2        # xmm2 = a

    # p_j = p[j] -> at (r10, r8*8)
    leaq    (%r10, %r8, 8), %rax
    movsd   (%rax), %xmm3        # xmm3 = p[j]

    # s_j = s[j] -> at (r9, r8*8)
    leaq    (%r9, %r8, 8), %rax
    movsd   (%rax), %xmm4        # xmm4 = s[j]

    # dot += a * p_j
    vmulsd  %xmm3, %xmm2, %xmm5  # xmm5 = a * p[j]
    vaddsd  %xmm5, %xmm0, %xmm0  # dot += a * p[j]

    # s[j] += a * r_val
    vmulsd  %xmm1, %xmm2, %xmm5  # xmm5 = a * r[i]
    vaddsd  %xmm5, %xmm4, %xmm4  # s[j] += a * r[i]

    # Store s[j]
    leaq    (%r9, %r8, 8), %rax
    movsd   %xmm4, (%rax)

    decq    %r8
    jnz     .Linner_loop
.Linner_done:

    # q[i] = dot
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    # Next outer iteration
    incq    %rax
    jmp     .Louter_check

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
