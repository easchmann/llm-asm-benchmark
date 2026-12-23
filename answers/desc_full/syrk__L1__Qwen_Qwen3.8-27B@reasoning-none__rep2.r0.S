    .text
    .globl syrk
    .type syrk, @function

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V x86-64:
    #   %rdi = n
    #   %rsi = m
    #   %rdx = C
    #   %rcx = A
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #
    # For each i from 0 to n-1:
    #   For each j from 0 to i:
    #     C[i][j] = beta * C[i][j] + alpha * (sum_k A[i][k] * A[j][k])
    #
    # Only lower triangle of C (j <= i) is updated.

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r15      # r15 = m
    movq    %rdx, %rbx      # rbx = C
    movq    %rcx, %r12      # r12 = A
    movsd   %xmm0, -40(%rbp)   # alpha
    movsd   %xmm1, -48(%rbp)   # beta

    # Outer loop: i from 0 to n-1
    xorl    %eax, %eax      # i = 0
.Louter:
    cmpq    %rax, %r14
    jge     .Ldone

    # For this i, iterate j from 0 to i
    xorl    %ecx, %ecx      # j = 0
.Linner:
    cmpq    %rax, %rcx
    jg      .Lnext_i

    # Compute dot = sum_k A[i][k] * A[j][k]
    # Row i of A starts at: A + i * m
    # Row j of A starts at: A + j * m
    movq    %rax, %rdx
    imulq   %r15, %rdx      # rdx = i * m
    leaq    (%r12, %rdx), %rdx   # rdx = &A[i][0]

    movq    %rcx, %rsi
    imulq   %r15, %rsi      # rsi = j * m
    leaq    (%r12, %rsi), %rsi   # rsi = &A[j][0]

    # Compute dot product using SSE2
    # Initialize accumulator
    xorps   %xmm2, %xmm2    # accumulator = 0

    # Handle the main loop for 2-double chunks
    movq    %r15, %r8
    shrq    $1, %r8         # r8 = m / 2 (number of 2-double chunks)

    # Check if m is odd
    testq   $1, %r15
    je      .Ldot_no_odd

    # m is odd: process the last element separately (or first, either works)
    # Let's process the first element, then the rest in pairs
    # Actually, it's easier to process the last element. Let me process pairs first, then the last.
    # If m is odd, the last element is at offset (m-1)*8
    # Let me just process pairs for (m/2) iterations, then handle the leftover.
    
    # Let me restructure: process all full pairs, then handle the odd one at the end.
    # For now, skip the odd handling and do it after the pair loop.

.Ldot_no_odd:
    # Process r8 pairs
    testq   %r8, %r8
    jz      .Ldot_handle_odd

    movq    %r8, %r9
.Ldot_loop:
    movupd  (%rdx), %xmm3
    movupd  (%rsi), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    leaq    16(%rdx), %rdx
    leaq    16(%rsi), %rsi
    decq    %r9
    jnz     .Ldot_loop

.Ldot_handle_odd:
    # If m was odd, process the remaining single element
    testq   $1, %r15
    je      .Ldot_done

    # The remaining element is at the current rdx and rsi (after processing m/2 pairs, 
    # we've advanced by (m/2)*16 bytes, so we're at offset (m/2)*16 from start)
    # For m odd, (m/2)*16 = ((m-1)/2)*16, and the last element is at offset (m-1)*8
    # Wait, let me check: m=5, m/2=2. After 2 pairs, we've processed 4 elements, 
    # advanced by 32 bytes. The 5th element is at offset 32, which is correct.
    movsd   (%rdx), %xmm3
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2    # This adds to lane 0 only

.Ldot_done:
    # Sum the two lanes of xmm2
    # xmm2 = [sum0, sum1], we need sum0 + sum1
    movhpd  %xmm2, %xmm3    # xmm3 = [sum1, sum1]
    addsd   %xmm3, %xmm2    # xmm2[0] = sum0 + sum1 = dot product

    # Now compute C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at C + i*n + j
    movq    %rax, %rdx
    imulq   %r14, %rdx      # rdx = i * n
    addq    %rcx, %rdx      # rdx = i * n + j
    leaq    (%rbx, %rdx), %rdx   # rdx = &C[i][j]

    movsd   (%rdx), %xmm3
    movsd   -48(%rbp), %xmm4     # beta
    mulsd   %xmm4, %xmm3         # xmm3 = beta * C[i][j]
    movsd   -40(%rbp), %xmm4     # alpha
    mulsd   %xmm2, %xmm4         # xmm4 = alpha * dot
    addsd   %xmm3, %xmm4         # xmm4 = beta*C[i][j] + alpha*dot
    movsd   %xmm4, (%rdx)

    # Increment j
    incq    %rcx
    jmp     .Linner

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
