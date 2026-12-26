    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m
# rsi = n
# rdx = A
# rcx = x
# r8  = y
# r9  = tmp
#
# Computes: y = A^T * (A * x)
# tmp = A * x   (length m)
# y   = A^T * tmp (length n)

atax:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = x
    movq    %r8,  %r15      # r15 = y
    movq    %r9,  %rbp      # rbp = tmp

    # ------------------------------------------------------------------
    # Step 1: tmp[i] = sum_j A[i*n + j] * x[j]   for i in [0, m)
    # ------------------------------------------------------------------

    movq    $0, %rax         # i = 0
.step1_i:
    cmpq    %rax, %rbx
    jge     .step1_done

    # Compute dot product of row i of A with x
    # Start with xmm0 = 0.0
    xorps   %xmm0, %xmm0
    movq    %r12, %r11       # r11 = n (loop counter)
    leaq    (%r13,%rax,8), %rdx   # rdx = &A[i*n]
    movq    %r14, %rcx       # rcx = x
    xorq    %r10, %r10       # r10 = j offset

.step1_j:
    cmpq    $0, %r11
    jle     .step1_j_done
    cmpq    $1, %r11
    jle     .step1_j_odd

    # Load 2 elements of A row i
    movapd  (%rdx,%r10,8), %xmm1
    # Load 2 elements of x
    movapd  (%rcx,%r10,8), %xmm2
    # Element-wise multiply and accumulate
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    addq    $2, %r10
    subq    $2, %r11
    jmp     .step1_j

.step1_j_odd:
    movsd   (%rdx,%r10,8), %xmm1
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

.step1_j_done:
    # Sum the two halves of xmm0
    movlpd  %xmm0, %xmm1    # xmm1 = low double of xmm0
    unpcklpd $0, %xmm1      # duplicate low double
    addpd   %xmm0, %xmm1    # xmm1 = low + low, high + high? No...
    # Actually, we want: sum = xmm0[0] + xmm0[1]
    # Let me use a cleaner approach:
    # xmm0 has [a, b] where a is low, b is high
    # We want a + b
    # Use: xmm1 = [a, 0], then addsd

    # Redo: extract and add
    # The addpd above is wrong. Let me restart the sum.
    
    # xmm0 contains the accumulated pairs. The sum of all elements is:
    # (xmm0[0] + xmm0[1])
    # We can do:
    #   xmm1 = [xmm0[0], xmm0[0]]  via unpcklpd
    #   xmm2 = [xmm0[1], xmm0[1]]  via unpckhpd
    #   xmm1 + xmm2 = [2*xmm0[0], 2*xmm0[1]]... no that's not right either.
    
    # Simplest: use movhpd to get high, movlpd to get low, add them.
    
    # Let me just do it correctly:
    # Clear xmm1 and xmm2
    xorps   %xmm1, %xmm1
    xorps   %xmm2, %xmm2
    
    # Get low part
    movlpd  %xmm0, %xmm1    # xmm1 = [xmm0_low, xmm0_low]
    # Get high part  
    movhpd  %xmm0, %xmm2    # xmm2 = [xmm0_high, xmm0_high]
    
    # Add them: xmm1 + xmm2 = [xmm0_low + xmm0_high, xmm0_low + xmm0_high]
    addpd   %xmm2, %xmm1    # xmm1 = [sum, sum]
    
    # Store low part to tmp[i]
    movlpd  %xmm1, (%rbp,%rax,8)

    incq    %rax
    jmp     .step1_i
.step1_done:

    # ------------------------------------------------------------------
    # Step 2: y[j] = sum_i tmp[i] * A[i*n + j]   for j in [0, n)
    # ------------------------------------------------------------------

    movq    $0, %rax               # j = 0
    movq    %r12, %r8
    salq    $3, %r8                # r8 = n * 8 = stride in bytes

.step2_j:
    cmpq    %rax, %r12
    jge     .step2_done

    # Compute dot product: sum over i of tmp[i] * A[i*n + j]
    xorps   %xmm0, %xmm0
    movq    %rbx, %r11             # r11 = m (loop counter over i)
    xorq    %r10, %r10             # r10 = i offset
    leaq    (%r13,%rax,8), %rdx    # rdx = &A[j] = A[0*n + j]
    movq    %rbp, %rcx             # rcx = tmp

.step2_i:
    cmpq    $0, %r11
    jle     .step2_i_done
    cmpq    $1, %r11
    jle     .step2_i_odd

    # Load A[i*n + j]
    movsd   (%rdx), %xmm1
    # Load tmp[i]
    movsd   (%rcx,%r10,8), %xmm2
    # Multiply
    mulsd   %xmm1, %xmm2
    # Accumulate
    addsd   %xmm2, %xmm0

    # Advance pointers
    addq    $8, %rcx
    addq    %r8, %rdx
    subq    $1, %r11
    jmp     .step2_i

.step2_i_odd:
    movsd   (%rdx), %xmm1
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    subq    $1, %r11

.step2_i_done:
    # Store result to y[j]
    movsd   %xmm0, (%r15,%rax,8)

    incq    %rax
    jmp     .step2_j
.step2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
