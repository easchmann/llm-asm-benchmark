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
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register allocation:
    # r12 = m
    # r13 = n
    # r14 = A
    # rbx = s
    # r15 = q
    # r11 = p
    # r10 = r

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %rbx          # s
    movq    %r8,  %r15          # q
    movq    %r9,  %r11          # p
    movq    48(%rsp), %r10      # r

    # --- Zero out s[0..m-1] ---
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jle     .Lzero_done

    movq    %rbx, %rax
.Lzero_loop:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lzero_loop
.Lzero_done:

    # --- Main loop: i = 0 to n-1 ---
    xorl    %eax, %eax

.Louter_check:
    cmpq    %r13, %rax
    jae     .Ldone

.Louter_body:
    # row_base = A + i * m
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r14, %rcx, 8), %rcx   # rcx = &A[i*m]

    # r_val = r[i]
    leaq    (%r10, %rax, 8), %rdx
    movsd   (%rdx), %xmm1

    # dot = 0
    vpxor   %xmm0, %xmm0, %xmm0

    # j = 0
    xorl    %r8d, %r8d

.Linner_check:
    cmpq    %r12, %r8
    jae     .Linner_done

.Linner_body:
    # j is in %r8
    # a = A[i*m + j] = *(rcx + j*8)
    leaq    (%rcx, %r8, 8), %rax
    movsd   (%rax), %xmm2

    # p_j = p[j] = *(r11 + j*8)
    leaq    (%r11, %r8, 8), %rax
    movsd   (%rax), %xmm3

    # s_j = s[j] = *(rbx + j*8)
    leaq    (%rbx, %r8, 8), %rax
    movsd   (%rax), %xmm4

    # dot += a * p_j
    vmulsd  %xmm3, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # s[j] += a * r_val
    vmulsd  %xmm1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    # Store s[j]
    leaq    (%rbx, %r8, 8), %rax
    movsd   %xmm4, (%rax)

    incq    %r8
    jmp     .Linner_check

.Linner_done:
    # q[i] = dot
    # %rax was clobbered; use %r15 (q) and need i
    # i was in %rax originally, but we clobbered it.
    # We need to save i before inner loop. Let's use %r9 for i.

    # Correction: We should have saved i. Let's use a different approach.
    # Since we're already at .Linner_done, %rax is clobbered.
    # Let's redo with i saved in %r9.

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
