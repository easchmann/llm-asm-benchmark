# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# 
# x86-64 System V ABI:
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (as low 64 bits of xmm0? No, actually alpha is in %xmm0)
#   Wait, the calling convention for doubles:
#   In System V AMD64 ABI, floating point arguments are passed in SSE registers.
#   The function signature is:
#   void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Let's check the order of arguments:
# Integer/pointer arguments: rdi, rsi, rdx, rcx, r8, r9
# Floating point arguments: xmm0, xmm1, xmm2, xmm3, ...
#
# The parameters are:
# 1. long n        -> %rdi
# 2. long m        -> %rsi
# 3. double alpha  -> %xmm0
# 4. double beta   -> %xmm1
# 5. double *C     -> %rdx
# 6. const double *A -> %rcx
#
# So:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C
#   %rcx = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Save callee-saved SSE registers
    movaps  %xmm6, -48(%rbp)
    movaps  %xmm7, -56(%rbp)
    movaps  %xmm14, -64(%rbp)
    movaps  %xmm15, -72(%rbp)
    # Also save %xmm0 and %xmm1 since we'll modify them or need them later
    movaps  %xmm0, -80(%rbp)  # alpha
    movaps  %xmm1, -88(%rbp)  # beta

    movq    %rdi, -96(%rbp)   # n
    movq    %rsi, -104(%rbp)  # m
    movq    %rdx, -112(%rbp)  # C
    movq    %rcx, -120(%rbp)  # A

    # Load alpha and beta into registers for repeated use
    movapd  -80(%rbp), %xmm12  # alpha
    movapd  -88(%rbp), %xmm13  # beta

    # n = -96(%rbp), m = -104(%rbp)
    # C = -112(%rbp), A = -120(%rbp)

    # We need to iterate over rows i from 0 to n-1
    # For each row i, iterate j from 0 to i
    # For each (i,j), compute dot product of A[i,:] and A[j,:], length m
    # Then C[i][j] = beta * C[i][j] + alpha * dot_product

    # Let's use:
    # r12 = n
    # r13 = m
    # r14 = C pointer
    # r15 = A pointer
    movq    -96(%rbp), %r12   # n
    movq    -104(%rbp), %r13  # m
    movq    -112(%rbp), %r14  # C
    movq    -120(%rbp), %r15  # A

    # Check if n == 0, though spec says n >= 1
    cmpq    $0, %r12
    je      .Ldone

    # Outer loop: i = 0 to n-1
    # We'll use %rax as i counter
    xorq    %rax, %rax        # i = 0

.Louter_loop:
    # Check if i >= n
    cmpq    %rax, %r12
    je      .Ldone

    # For row i, j goes from 0 to i
    # Inner loop: j = 0 to i
    xorq    %rbx, %rbx        # j = 0

.Linner_loop:
    # Check if j > i
    cmpq    %rax, %rbx
    ja      .Lnext_i

    # Compute dot product of A[i,:] and A[j,:], both length m
    # A[i,k] is at A + i*m + k
    # A[j,k] is at A + j*m + k

    # Let's compute the dot product
    # sum = 0.0
    # for k = 0 to m-1:
    #     sum += A[i,k] * A[j,k]

    # Pointers to current elements
    # ptr_i = A + i*m
    # ptr_j = A + j*m
    movq    %r15, %rcx        # rcx = A
    movq    %rax, %rdi        # rdi = i
    mulq    %r13, %rdi        # rdi = i * m
    addq    %rcx, %rdi        # rdi = ptr_i
    movq    %r15, %rdx        # rdx = A
    movq    %rbx, %rsi        # rsi = j
    mulq    %r13, %rsi        # rsi = j * m
    addq    %rdx, %rsi        # rsi = ptr_j

    # Compute dot product using SSE2
    # Initialize accumulator
    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorpd   %xmm1, %xmm1      # sum_high = 0.0 (if we do pairwise)

    # Let's do a simple loop for the dot product
    # k = 0 to m-1
    xorq    %rdi, %rdi        # k = 0 (reusing rdi)

.Ldot_loop:
    cmpq    %r13, %rdi
    je      .Ldot_done

    # Load A[i, k] and A[j, k]
    # A[i,k] is at rsi (ptr_i) + k*8
    # Wait, I overwrote rsi. Let me re-do this.

    # Actually, let me restructure. Let me save the pointers differently.
    
    # Let me use different registers for the pointers in the dot product loop
    # I'll save the base pointers before the inner loop

    # Actually, let me redo the structure more carefully.

.Louter_loop2:
    cmpq    %rax, %r12
    je      .Ldone

    xorq    %rbx, %rbx        # j = 0

.Linner_loop2:
    cmpq    %rax, %rbx
    ja      .Lnext_i2

    # Compute dot product of A[i,:] and A[j,:]
    # Save current i and j to stack or use them
    # ptr_i = A + i*m, ptr_j = A + j*m
    
    # Compute ptr_i
    movq    %rax, %r11        # r11 = i
    mulq    %r13, %r11        # r11 = i * m
    addq    %r15, %r11        # r11 = ptr_i
    
    # Compute ptr_j
    movq    %rbx, %r10        # r10 = j
    mulq    %r13, %r10        # r10 = j * m
    addq    %r15, %r10        # r10 = ptr_j

    # Dot product: sum_{k=0}^{m-1} A[i,k] * A[j,k]
    # Use SSE2
    xorpd   %xmm0, %xmm0      # accumulator
    
    # We'll loop m times, or we can do 2 at a time with packed doubles
    # Let's do 2 at a time using packed SSE2
    movq    %r13, %r9         # r9 = m (remaining iterations)
    # Actually, let's just use a simple counter
    movq    $0, %r9           # k = 0

.Ldot_loop2:
    cmpq    %r13, %r9
    je      .Ldot_done2

    # Load two doubles from ptr_i and ptr_j if possible
    # But we need to handle odd m carefully
    # For simplicity, let's do one at a time first, then optimize
    
    # Load A[i,k]
    movsd   (%r11,%r9,8), %xmm1
    # Load A[j,k]
    movsd   (%r10,%r9,8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0
    
    incq    %r9
    jmp     .Ldot_loop2

.Ldot_done2:
    # xmm0 contains the dot product
    # Now compute: C[i,j] = beta * C[i,j] + alpha * dot_product
    # C[i,j] is at C + i*n + j
    
    # Compute index: i*n + j
    movq    %rax, %r11        # r11 = i
    mulq    %r12, %r11        # r11 = i * n
    addq    %rbx, %r11        # r11 = i * n + j
    leaq    (%r14,%r11,8), %r11  # r11 = &C[i,j]
    
    # Load C[i,j]
    movsd   (%r11), %xmm1
    # Multiply by beta
    mulsd   %xmm13, %xmm1     # beta * C[i,j]
    # Load alpha * dot_product
    mulsd   %xmm12, %xmm0     # alpha * dot_product
    # Add
    addsd   %xmm1, %xmm0      # beta * C[i,j] + alpha * dot_product
    # Store back
    movsd   %xmm0, (%r11)

    # Next j
    incq    %rbx
    jmp     .Linner_loop2

.Lnext_i2:
    # Next i
    incq    %rax
    jmp     .Louter_loop2

.Ldone:
    # Restore callee-saved SSE registers
    movaps  -48(%rbp), %xmm6
    movaps  -56(%rbp), %xmm7
    movaps  -64(%rbp), %xmm14
    movaps  -72(%rbp), %xmm15

    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk

Wait, I have some issues with my code. Let me rewrite it more carefully. I'm reusing registers incorrectly and the flow is messy. Let me start over with a cleaner approach.

