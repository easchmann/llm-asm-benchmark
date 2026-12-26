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
    # After 5 pushes, original rsp is at current rsp + 5*8 = rsp+40
    # r (7th arg) was at original rsp+8, which is now rsp+40+8 = rsp+48
    
    # Save pointers
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # s
    movq    %r9,  %r14      # p
    movq    %r8,  %rbx      # q
    movq    48(%rsp), %r15  # r

    # m = %rdi, n = %rsi

    # --- Zero out s[0..m-1] ---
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
    movq    %rdi, %r8            # r8 = j count = m
    testq   %r8, %r8
    je      .Linner_done

    # Pointers for inner loop
    movq    %r13, %r9            # r9 = s pointer (start)
    movq    %r14, %r10           # r10 = p pointer (start)
    # rcx = row base (already set)

.Linner_loop:
    # a = A[i*m + j] -> at (rcx + j*8)
    leaq    (%rcx, %r8, 8), %rax
    movsd   (%rax), %xmm2        # xmm2 = a

    # p_j = p[j] -> at (r10 + j*8)
    leaq    (%r10, %r8, 8), %rax
    movsd   (%rax), %xmm3        # xmm3 = p[j]

    # s_j = s[j] -> at (r9 + j*8)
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
    # We need to use the current value of i (in %rax) to index q
    # But %rax was clobbered in the inner loop (used as temp for addresses)
    # We need to save i separately. Let's fix this.
    
    # Correction: We should have saved i in a callee-saved register.
    # Let's restart with a cleaner approach using %r13 for s, %r14 for p, 
    # %rbx for q, %r12 for A, %r15 for r, and use %r10 for i.
    
    # Actually, let me rewrite the entire function more carefully.

    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    movq    48(%rsp), %r15  # r15 = r
    movq    %rcx, %r14      # r14 = s
    movq    %r9,  %rbx      # rbx = p
    movq    %r8,  %r14      # Wait, I need to keep track. Let me use:
    
    # Let's use:
    # r12 = m
    # r13 = n
    # r14 = A
    # rbx = s
    # r15 = q
    # r11 = p
    # r10 = r
    
    # Redo register allocation:
    # Args: m=%rdi, n=%rsi, A=%rdx, s=%rcx, q=%r8, p=%r9, r=[rsp+8]
    
    # Save to:
    # r12 = m
    # r13 = n  
    # r14 = A
    # rbx = s
    # r15 = q
    # r11 = p
    # r10 = r
    
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %rbx      # s
    movq    %r8,  %r15      # q
    movq    %r9,  %r11      # p
    movq    48(%rsp), %r10  # r

    # Zero out s[0..m-1]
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

    # Main loop: i = 0 to n-1
    xorl    %eax, %eax

.Louter_check:
    cmpq    %r13, %rax
    jae     .Ldone

.Louter_body:
    # row_base = A + i * m
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r14, %rcx, 8), %rcx  # rcx = &A[i*m]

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
    leaq    (%r15, %rax, 8), %rax
    movsd   %xmm0, (%rax)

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
