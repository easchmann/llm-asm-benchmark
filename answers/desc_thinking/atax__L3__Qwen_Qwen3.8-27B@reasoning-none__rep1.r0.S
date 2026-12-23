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
    # We compute each tmp[i] using a dot product over n elements.

    movq    $0, %rax         # i = 0
.step1_i:
    cmpq    %rax, %rbx
    jge     .step1_done

    # Compute dot product of row i of A with x
    # Start with xmm0 = 0.0
    xorps   %xmm0, %xmm0
    movq    %r12, %rcx      # rcx = j loop count = n
    leaq    (%r13,%rax,8), %rdi   # rdi = &A[i*n]  (A[i][0])
    movq    %r14, %rsi      # rsi = x
    # Now rdi = base of row i, rsi = x, rcx = n (number of doubles)

    # We'll do the dot product in 2-double chunks
    # j goes from 0 to n-1, step 2
    leaq    (%r13,%rax,8), %rdx   # rdx = &A[i*n]
    movq    %r14, %rcx            # rcx = x

    movq    %r12, %r11            # r11 = n (loop counter)
    xorq    %r10, %r10            # r10 = 0 offset

.step1_j:
    cmpq    $0, %r11
    jle     .step1_j_done
    # Process 2 elements if possible
    cmpq    $1, %r11
    jle     .step1_j_odd

    # Load A[i][j] and A[i][j+1]
    movapd  (%rdx,%r10,8), %xmm1   # xmm1 = A[i*n + j], A[i*n + j+1]
    movapd  (%rcx,%r10,8), %xmm2   # xmm2 = x[j], x[j+1]
    mulpd   %xmm2, %xmm1           # xmm1 = element-wise product
    addpd   %xmm1, %xmm0           # accumulate

    addq    $2, %r10
    subq    $2, %r11
    jmp     .step1_j

.step1_j_odd:
    # One element remaining
    movapd  (%rdx,%r10,8), %xmm1   # xmm1 = A[i*n + j]
    movapd  (%rcx,%r10,8), %xmm2   # xmm2 = x[j]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

.step1_j_done:
    # Sum the two halves of xmm0
    movlpd  %xmm1, %xmm0           # xmm1 = low double of xmm0
    addpd   %xmm1, %xmm0           # xmm0 = sum of both
    # Store to tmp[i]
    movlpd  %xmm0, (%rbp,%rax,8)

    incq    %rax
    jmp     .step1_i
.step1_done:

    # ------------------------------------------------------------------
    # Step 2: y[j] = sum_i tmp[i] * A[i*n + j]   for j in [0, n)
    # ------------------------------------------------------------------
    # For each column j of A, compute dot product with tmp.
    # A[i*n + j] for i in [0, m).

    movq    $0, %rax               # j = 0
.step2_j:
    cmpq    %rax, %r12
    jge     .step2_done

    # Compute dot product: sum over i of tmp[i] * A[i*n + j]
    xorps   %xmm0, %xmm0
    movq    %rbx, %r11             # r11 = m (loop counter over i)
    xorq    %r10, %r10             # r10 = i offset

    # We need to access A[i*n + j] which is at A + i*n + j
    # Since n is variable, we compute the address each iteration.
    # Alternatively, we can precompute stride = n*8 bytes.
    # A[i*n + j] = A + (i*n + j) * 8 = A + j*8 + i*(n*8)

    # Let's use: base = A + j*8, then advance by n*8 each time
    # But that requires multiplying by 8 each step or precomputing stride.
    # Precompute stride in bytes = n * 8
    movq    %r12, %r8              # r8 = n
    salq    $3, %r8                # r8 = n * 8 = stride in bytes

    leaq    (%r13,%rax,8), %rdx    # rdx = &A[0*n + j] = &A[j]
    movq    %rbp, %rcx             # rcx = tmp

.step2_i:
    cmpq    $0, %r11
    jle     .step2_i_done
    cmpq    $1, %r11
    jle     .step2_i_odd

    # Load two A elements: A[i*n+j] and A[(i+1)*n+j]
    movapd  (%rdx), %xmm1          # A[i*n + j]
    movapd  (%rdx,%r8), %xmm2      # A[(i+1)*n + j]
    # Pack them into one register
    # xmm1: [A[i*n+j]], xmm2: [A[(i+1)*n+j]]
    # We want to load tmp[i] and tmp[i+1]
    movapd  (%rcx,%r10,8), %xmm3   # tmp[i], tmp[i+1]
    # We need: tmp[i]*A[i*n+j] + tmp[i+1]*A[(i+1)*n+j]
    # Use unpack to get individual elements, or use shuffle
    # Simpler: do two scalar multiplies

    # Get low element of xmm1 and multiply with low of xmm3
    movlpd  %xmm4, %xmm1           # xmm1 = A[i*n+j]
    movlpd  %xmm4, %xmm3           # save tmp[i]
    mulsd   %xmm1, %xmm3           # xmm3 = tmp[i] * A[i*n+j]

    # Get high element of original xmm1 (A[(i+1)*n+j])
    movhpd  %xmm4, %xmm1           # xmm1 = A[(i+1)*n+j]
    movhpd  %xmm4, %xmm2           # wait, we need tmp[i+1]
    # Actually let me redo this more carefully.

    # Let me restart the inner loop with a cleaner approach:
    # Just process one element at a time to keep it simple and correct.

    jmp     .step2_i_scalar

.step2_i_scalar:
    # Single element: tmp[i] * A[i*n + j]
    movsd   (%rcx,%r10,8), %xmm1   # xmm1 = tmp[i]
    movsd   (%rdx), %xmm2           # xmm2 = A[i*n + j]
    mulsd   %xmm1, %xmm2           # xmm2 = tmp[i] * A[i*n+j]
    addsd   %xmm2, %xmm0           # accumulate

    addq    $1, %r10
    addq    %r8, %rdx              # advance A pointer by stride
    subq    $1, %r11
    jmp     .step2_i

.step2_i_odd:
    # One element left (shouldn't reach here if we always take 2, but safe)
    movsd   (%rcx,%r10,8), %xmm1
    movsd   (%rdx), %xmm2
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
