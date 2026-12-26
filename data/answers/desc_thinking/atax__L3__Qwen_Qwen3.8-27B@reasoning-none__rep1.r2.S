    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 ABI:
# rdi = m
# rsi = n
# rdx = A
# rcx = x
# r8  = y
# r9  = tmp
#
# Computes: y = A^T * (A * x)

atax:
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

    # Precompute stride for step 2: n * 8 bytes
    movq    %r12, %r10
    salq    $3, %r10        # r10 = n * 8

    # ------------------------------------------------------------------
    # Step 1: tmp[i] = sum_j A[i*n + j] * x[j]   for i in [0, m)
    # ------------------------------------------------------------------

    xorq    %rax, %rax       # i = 0
.step1_i:
    cmpq    %rax, %rbx
    jge     .step1_done

    # Compute address of row i: A + i*n elements
    movq    %rax, %r11
    imulq   %r12, %r11
    leaq    (%r13,%r11,8), %rdx   # rdx = &A[i*n]

    movq    %r14, %rcx       # rcx = x
    xorq    %r11, %r11       # r11 = j offset (element index, starts at 0)
    movq    %r12, %r12_tmp   # Hmm, can't use r12_tmp. Let me use another reg.
    
    # I need to preserve n. Let me reload it or use a different counter approach.
    # Actually, I can just count down from n using a copy.
    movq    %rsi, %r11       # r11 = n (remaining)
    xorq    %r14, %r14       # r14 = offset? No, r14 is x.
    
    # Let me use: r11 = remaining j count, r14 = x pointer (already loaded)
    # Offset in elements: I'll track it separately.
    
    # Simplest: use two loops or a single loop with scalar.
    # Let me just do scalar for clarity and correctness.
    
    xorpd   %xmm0, %xmm0    # accumulator
    movq    %r14, %rcx      # rcx = x
    leaq    (%r13,%r11,8), %rdx  # Wait, r11 was just set to n, but I need the row start.
    
    # I clobbered rdx. Let me redo.
    
    # OK let me start fresh with a clean design:
    
    # I'll use:
    # rax = outer loop index
    # rdx = pointer to current A element
    # rcx = pointer to current x element  
    # r11 = loop counter
    # xmm0 = accumulator

    # Redo step 1:
    xorq    %rax, %rax
.step1_i2:
    cmpq    %rax, %rbx
    jge     .step1_done2

    # Row start: A + rax*n*8
    movq    %rax, %r11
    imulq   %r12, %r11
    leaq    (%r13,%r11,8), %rdx

    movq    %r14, %rcx
    xorpd   %xmm0, %xmm0
    movq    %r12, %r11     # r11 = n, count

.step1_j2:
    testq   %r11, %r11
    jle     .step1_j2_done

    # Scalar: load A[j], x[j], multiply, accumulate
    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jmp     .step1_j2

.step1_j2_done:
    movsd   %xmm0, (%rbp,%rax,8)
    incq    %rax
    jmp     .step1_i2
.step1_done2:

    # ------------------------------------------------------------------
    # Step 2: y[j] = sum_i tmp[i] * A[i*n + j]   for j in [0, n)
    # ------------------------------------------------------------------

    xorq    %rax, %rax       # j = 0
.step2_j2:
    cmpq    %rax, %r12
    jge     .step2_done2

    leaq    (%r13,%rax,8), %rdx   # &A[j]
    movq    %rbp, %rcx            # tmp
    movq    %rbx, %r11            # m
    xorpd   %xmm0, %xmm0

.step2_i2:
    testq   %r11, %r11
    jle     .step2_i2_done

    movsd   (%rdx), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    addq    $8, %rcx
    addq    %r10, %rdx
    decq    %r11
    jmp     .step2_i2

.step2_i2_done:
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .step2_j2
.step2_done2:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
