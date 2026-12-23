.text
.globl gemm
.type gemm, @function

# System V AMD64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = alpha (double in xmm0)
# r8  = beta  (double in xmm1)
# r9  = C
# [rsp+8]  = A
# [rsp+16] = B

# We need to be careful: the first 6 integer args are in rdi, rsi, rdx, rcx, r8, r9
# But alpha and beta are doubles, so they go in xmm0 and xmm1.
# Wait, the calling convention for the function:
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# Parameters in order:
# 1. ni      -> rdi
# 2. nj      -> rsi
# 3. nk      -> rdx
# 4. alpha   -> xmm0
# 5. beta    -> xmm1
# 6. C       -> rcx
# 7. A       -> r8
# 8. B       -> r9

# Actually, let me double-check the System V ABI. For a function with mixed integer and floating point parameters:
# The first 6 integer arguments are passed in rdi, rsi, rdx, rcx, r8, r9.
# The first 8 floating point arguments are passed in xmm0 through xmm7.
# But we need to track which parameters are integer and which are floating point in order.

# Let me re-read the parameter list:
# 1. long ni          -> integer, rdi
# 2. long nj          -> integer, rsi
# 3. long nk          -> integer, rdx
# 4. double alpha     -> float, xmm0
# 5. double beta      -> float, xmm1
# 6. double *C        -> pointer (integer), rcx
# 7. const double *A  -> pointer (integer), r8
# 8. const double *B  -> pointer (integer), r9

# Yes, this is correct.

# We'll implement the basic triple loop:
# for i in 0..ni-1:
#   for j in 0..nj-1:
#     sum = 0
#     for k in 0..nk-1:
#       sum += A[i][k] * B[k][j]
#     C[i][j] = alpha * sum + beta * C[i][j]

# For efficiency, we'll use SSE2/AVX to process multiple elements.
# Let's do a simple implementation first with scalar loops, but using FMA or multiply-add.

# Actually, let's use a straightforward approach with some optimizations:
# - Use AVX to process 4 doubles at a time where possible.
# - But the inner loop is over k, so for each (i,j) we accumulate over nk elements.

# Let's do a clean implementation. We'll save callee-saved registers we use.

# Callee-saved registers we might use: rbx, rbp, r12, r13, r14, r15, xmm6-xmm15

# Let me think about this more carefully. The simplest correct implementation:

# Save rbp and set up frame if needed, or just use stack.

# Actually, let's use a simple approach:
# - Save any callee-saved registers we use
# - Use local variables on stack for loop counters and pointers

# Let's define our approach:
# Outer loop: i from 0 to ni-1
#   Middle loop: j from 0 to nj-1
#     Inner loop: k from 0 to nk-1, accumulating A[i][k] * B[k][j]
#   Then C[i][j] = alpha * acc + beta * C[i][j]

# For the inner loop, we can unroll or use vectorization. Let's keep it simple first.

# Registers:
# r12 = i
# r13 = j  
# r14 = k
# r15 = ni
# rbp = nj (save original rsi? No, rsi is caller-saved, we can use it)
# Actually, let's use:
# r12 = ni
# r13 = nj
# r14 = nk
# r15 = pointer to alpha? No, alpha is in xmm0 initially.
# Let's save alpha and beta.

# Let me restructure:

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Set up stack frame for local variables
    subq    $32, %rsp       # 32 bytes of local space

    # Load parameters
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk

    # Save alpha and beta to stack (they're in xmm0, xmm1)
    movsd   %xmm0, -8(%rsp)   # alpha
    movsd   %xmm1, -16(%rsp)  # beta

    # Pointers
    movq    %rcx, %r11      # r11 = C base
    # A is in r8, B is in r9, but we'll recompute offsets

    # Initialize i = 0
    xorl    %eax, %eax
    movl    %eax, -24(%rsp)  # i counter on stack? Let's use registers.

    # Let's use registers for loop counters:
    # r15 = i
    # r10 = j (r10 is caller-saved, we can use it)
    # r11 = k (already have C in r11, let's change)

    # Let me reassign:
    # r12 = ni
    # r13 = nj  
    # r14 = nk
    # r15 = i (outer loop counter)
    # r10 = j (middle loop counter)
    # r11 = k (inner loop counter) -- but r11 holds C. Let's save C elsewhere.

    # Let me redo register allocation:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = i
    # r10 = j
    # r11 = k
    # rbx = C pointer
    # rbp = A pointer (we saved rbp on stack, can use the value)
    # Actually, let's just use stack for pointers too, or use more registers.

    # Let me use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = i
    # r10 = j
    # r11 = k
    # rbx = C
    # rbp = A (original r8)
    # r14 was nk, let's use rbx for C, and load A/B fresh each time or store in regs.

    movq    %rcx, %rbx      # rbx = C
    movq    %r8,  -24(%rsp) # A pointer to stack
    movq    %r9,  -32(%rsp) # B pointer to stack

    # i = 0
    xorl    %r15d, %r15d    # r15 = i = 0

outer_loop:
    cmpl    %r12d, %r15d    # i < ni?
    jge     .Ldone

    # j = 0
    xorl    %r10d, %r10d

middle_loop:
    cmpl    %r13d, %r10d    # j < nj?
    jge     .Lnext_i

    # Accumulator = 0.0
    xorps   %xmm0, %xmm0    # accumulator for sum

    # k = 0
    xorl    %r11d, %r11d

inner_loop:
    cmpl    %r14d, %r11d    # k < nk?
    jge     .Lupdate_c

    # Compute offset for A[i][k]: i * nk + k
    # A is in memory at A + (i * nk + k) * 8
    # B[k][j]: k * nj + j, so B + (k * nj + j) * 8

    # Load A[i][k]
    movq    -24(%rsp), %rax  # A
    imulq   %r12, %rax, %rax  # Wait, nk is in r14, not r12. r12 = ni.
    # A[i][k] is at A + (i * nk + k) * 8
    # i * nk: r15 * r14
    movq    %r15, %rax
    imulq   %r14, %rax        # rax = i * nk
    addq    %r11, %rax        # rax = i * nk + k
    leaq    (%rax, %rax, 7), %rax  # rax *= 8
    movq    -24(%rsp), %rbp    # rbp = A pointer
    addq    %rbp, %rax         # rax = &A[i][k]
    movsd   (%rax), %xmm1       # xmm1 = A[i][k]

    # Load B[k][j]: B + (k * nj + j) * 8
    movq    %r11, %rax
    imulq   %r13, %rax        # rax = k * nj
    addq    %r10, %rax        # rax = k * nj + j
    leaq    (%rax, %rax, 7), %rax  # rax *= 8
    movq    -32(%rsp), %rdx    # rdx = B pointer
    addq    %rdx, %rax         # rax = &B[k][j]
    movsd   (%rax), %xmm2       # xmm2 = B[k][j]

    # Multiply and add to accumulator
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # k++
    incl    %r11d
    jmp     .Linner_loop

.Lupdate_c:
    # C[i][j] = alpha * sum + beta * C[i][j]
    # Load C[i][j]
    movq    %r15, %rax
    imulq   %r13, %rax        # rax = i * nj
    addq    %r10, %rax        # rax = i * nj + j
    leaq    (%rax, %rax, 7), %rax  # rax *= 8
    addq    %rbx, %rax         # rax = &C[i][j]

    movsd   (%rax), %xmm2      # xmm2 = C[i][j]

    # xmm0 = alpha * sum
    movsd   -8(%rsp), %xmm1    # xmm1 = alpha
    mulsd   %xmm0, %xmm1       # xmm1 = alpha * sum

    # xmm2 = beta * C[i][j]
    movsd   -16(%rsp), %xmm3   # Need another xmm. Let's use xmm3.
    mulsd   %xmm2, %xmm3       # xmm3 = beta * C[i][j]

    # xmm1 = alpha*sum + beta*C
    addsd   %xmm3, %xmm1

    # Store back to C[i][j]
    movsd   %xmm1, (%rax)

    # j++
    incl    %r10d
    jmp     .Lmiddle_loop

.Lnext_i:
    # i++
    incl    %r15d
    jmp     .Louter_loop

.Ldone:
    # Restore stack
    addq    $32, %rsp

    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Linner_loop:
    cmpl    %r14d, %r11d
    jge     .Lupdate_c
    movq    -24(%rsp), %rax
    movq    %r15, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    leaq    (%rax, %rax, 7), %rax
    movq    -24(%rsp), %rbp
    addq    %rbp, %rax
    movsd   (%rax), %xmm1
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%rax, %rax, 7), %rax
    movq    -32(%rsp), %rdx
    addq    %rdx, %rax
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incl    %r11d
    jmp     .Linner_loop

.size gemm, .-gemm
