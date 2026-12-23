    .file   "atax.S"
    .text
    .globl  atax
    .type   atax, @function

atax:
    # void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
    #
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp
    #
    # We need to compute y = A^T (A x)
    # Step 1: tmp = A x  (m x 1 vector)
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # Step 2: y = A^T tmp  (n x 1 vector)
    #   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to local registers
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rbp = tmp (we'll reuse rbp)
    mov     %rdi, %r12    # m
    mov     %rsi, %r13    # n
    mov     %rdx, %r14    # A
    mov     %rcx, %r15    # x
    mov     %r8,  %rbx    # y
    mov     %r9,  %rbp    # tmp

    # === Step 1: tmp = A * x ===
    # For each i in [0, m):
    #   tmp[i] = dot(A[i*n..], x, n)

    # If m == 0, skip (but m >= 1 guaranteed)
    test    %r12, %r12
    jle     L_step2_done

L_loop1_outer:
    # i is in %rcx (loop counter, 0 to m-1)
    # Let's use %rcx as i
    # Actually, let's set up the outer loop
    mov     $0, %rcx       # i = 0

L_loop1_i:
    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # Load address of A[i*n]
    # A_ptr = r14 + i * n * 8
    mov     %r12, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %r14, %rax     # rax = &A[i*n]

    # Now compute dot product of n doubles starting at rax with x (r15)
    # Use SSE2/AVX for the dot product

    # Initialize accumulators
    # We'll do this in a simple loop, accumulating into xmm registers
    # For simplicity and correctness, let's do a scalar-ish loop but use SSE for load/multiply
    # Actually, let's use a proper unrolled or simple loop

    # Simple approach: iterate j from 0 to n-1
    mov     $0, %r8        # j = 0

    # Initialize sum to 0
    xorpd   %xmm0, %xmm0   # sum = 0

    test    %r13, %r13
    jle     L_loop1_i_done

L_loop1_j:
    # Load A[i*n + j]
    # addr = rax + j*8
    mov     %r8, %rax2
    shl     $3, %rax2
    add     %r14, %rax2   # This is wrong, rax2 isn't a register
    # Let me redo this more carefully

    # Let me restructure. I'll use different registers.

L_loop1_i:
    # i is in %rcx
    # Compute base pointer for row i of A
    mov     %rcx, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %r14, %rax     # rax = &A[i*n + 0]

    # Initialize dot product
    xorpd   %xmm0, %xmm0

    mov     $0, %r8        # j = 0

    test    %r13, %r13
    jle     L_loop1_i_done

L_loop1_j:
    # addr = rax + j*8
    mov     %r8, %rax2    # This won't work, let me use a different approach

    # Let's just use:
    # Load from rax and r15 with offset
    # Actually, I can compute address as rax + (r8 << 3)
    # But I can't shift an immediate into a memory operand easily
    # Let me use:
    #   movq r8, rax2 -> no, I'll just add

    # Simplest: 
    #   lea    0(%rax,%r8,8), %r8_temp  -- but I need to save r8

    # Let me just do it straightforwardly:
    mov     %r8, %rax2    # rax2 = j
    shl     $3, %rax2
    add     %rax, %rax2    # rax2 = rax + j*8
    movsd   0(%rax2), %xmm1   # xmm1 = A[i*n+j]
    # Load x[j]
    # addr_x = r15 + j*8
    mov     %r8, %rax3    # We don't have rax3 in x86-64! Only 16 GPRs
    # Oops. Let me be more careful with register usage.

    # Let me redo this with proper register discipline.

# Restart with careful register allocation:
# Callee-saved: rbx, rbp, r12-r15
# Args saved: r12=m, r13=n, r14=A, r15=x, rbx=y, rbp=tmp
# Free for use: rax, rcx, rdx, rsi, rdi, r8-r11
# xmm registers are available (caller-saved, but we're in a leaf-ish function after push)

    # Actually let me start over more carefully.

# Clean restart:

atax:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12    # m
    mov     %rsi, %r13    # n
    mov     %rdx, %r14    # A
    mov     %rcx, %r15    # x
    mov     %r8,  %rbx    # y
    mov     %r9,  %rbp    # tmp

    # Step 1: tmp = A*x
    # tmp[i] = sum_j A[i*n+j]*x[j] for i=0..m-1

    # If m==0 or n==0, handle edge cases (though m,n>=1 guaranteed)
    test    %r12, %r12
    jle     L_to_step2

    mov     $0, %rcx      # i = 0

L_step1_i:
    # Compute tmp[i]
    # base_A = A + i*n*8
    mov     %rcx, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %r14, %rax    # rax = &A[i*n]

    # Dot product with x
    xorpd   %xmm0, %xmm0
    mov     $0, %r8       # j = 0

    test    %r13, %r13
    jle     L_step1_i_done

L_step1_j:
    # Load A[i*n+j]: address = rax + j*8
    # Load x[j]: address = r15 + j*8
    mov     %r8, %rdx
    shl     $3, %rdx
    add     %rax, %rdx    # rdx = &A[i*n+j]
    movsd   0(%rdx), %xmm1
    mov     %r8, %rdx
    shl     $3, %rdx
    add     %r15, %rdx    # rdx = &x[j]
    movsd   0(%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r13, %r8
    jb      L_step1_j

L_step1_i_done:
    # Store to tmp[i]
    # tmp + i*8
    mov     %rcx, %rax
    shl     $3, %rax
    add     %rbp, %rax
    movsd   %xmm0, 0(%rax)

    inc     %rcx
    cmp     %r12, %rcx
    jb      L_step1_i

L_to_step2:
    # Step 2: y = A^T * tmp
    # y[j] = sum_i A[i*n+j] * tmp[i] for j=0..n-1

    test    %r13, %r13
    jle     L_done

    mov     $0, %rcx      # j = 0

L_step2_j:
    # y[j] = sum_i A[i*n+j] * tmp[i]
    xorpd   %xmm0, %xmm0
    mov     $0, %r8       # i = 0

    test    %r12, %r12
    jle     L_step2_j_done

L_step2_i:
    # A[i*n+j] = A + (i*n + j)*8
    # tmp[i] = tmp + i*8
    mov     %r8, %rax
    imul    %r13, %rax
    add     %rcx, %rax    # rax = i*n + j
    shl     $3, %rax
    add     %r14, %rax    # rax = &A[i*n+j]
    movsd   0(%rax), %xmm1

    mov     %r8, %rax
    shl     $3, %rax
    add     %rbp, %rax    # rax = &tmp[i]
    movsd   0(%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r12, %r8
    jb      L_step2_i

L_step2_j_done:
    # Store to y[j]
    mov     %rcx, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   %xmm0, 0(%rax)

    inc     %rcx
    cmp     %r13, %rcx
    jb      L_step2_j

L_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
