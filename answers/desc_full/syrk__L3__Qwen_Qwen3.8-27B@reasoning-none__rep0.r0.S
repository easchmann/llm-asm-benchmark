# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# x86-64 System V ABI
#
# Registers on entry:
#   %rdi = n
#   %rsi = m
#   %rdx = alpha (as double in lower 64 bits of %rdx? No, alpha is a double arg)
#   Actually in System V, doubles are passed in XMM registers for non-integer types?
#   Wait: for `double alpha, double beta`, they are passed in %xmm0 and %xmm1.
#   %rcx = C pointer
#   %r8  = A pointer
#   %r9  = (unused / may be clobbered)
#
# So:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#
# We need to compute for i = 0..n-1, j = 0..i:
#   C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
#
# Strategy: For each pair (i, j) with j <= i, compute the dot product of row i and row j of A.
# Then update C[i][j].

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $0, %rsp        # alignment not critical here but keep stack 16-byte aligned if needed
                            # Actually, we should ensure 16-byte alignment for SSE stores if we use them.
                            # Let's just be careful.

    # Save arguments
    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = m
    movd    %xmm0, %xmm2    # xmm2 = alpha
    movd    %xmm1, %xmm3    # xmm3 = beta
    movq    %rcx, %r12      # r12 = C
    movq    %r8, %r13       # r13 = A

    # Check if n == 0 or m == 0, return early
    testq   %r10, %r10
    je      .Ldone
    testq   %r11, %r11
    je      .Ldone

    # We'll iterate i from 0 to n-1
    movq    $0, %rax        # rax = i
.Louter:
    cmpq    %rax, %r10
    jge     .Ldone

    # For this i, iterate j from 0 to i
    movq    $0, %rbx        # rbx = j
.Lmid:
    cmpq    %rax, %rbx
    jg      .Lnext_i

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # A[i] starts at A + i*m*8
    # A[j] starts at A + j*m*8
    # We need to load rows of A.

    # Pointers to rows
    movq    %r13, %r14      # r14 = base of A[i]
    imulq   %r11, %rax      # rax * m
    shlq    $3, %rax        # * 8
    addq    %r14, %r14      # r14 = &A[i][0]

    movq    %r13, %r15      # r15 = base of A[j]
    imulq   %r11, %rbx      # rbx * m
    shlq    $3, %rbx        # * 8
    addq    %r15, %r15      # r15 = &A[j][0]

    # Compute dot product of r14 and r15, length m (doubles)
    # We'll use a simple loop. Could unroll for performance but let's keep it clear.
    # Use SSE to accumulate.

    pxor    %xmm4, %xmm4    # xmm4 = 0.0
    xorl    %ecx, %ecx      # ecx = k counter
.Ldot:
    cmpq    %r11, %rcx      # Wait, %rcx was C. We need a temp register.
    # Hmm, I used %rcx for C but now I'm using %ecx as counter. Let me use %r9 instead.
    # Let me restart the register allocation more carefully.

    # Let me redo this. I'll use:
    # %r10 = n
    # %r11 = m
    # %xmm2 = alpha
    # %xmm3 = beta
    # %r12 = C
    # %r13 = A
    # %r14 = i (outer)
    # %r15 = j (middle)
    # %r9  = k (inner)
    # %r8  = temp for pointers
    # %rax, %rbx, %rcx = temps

    # Let me restructure.
    jmp     .Lrestructure

.Ldone:
    addq    $0, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lrestructure:
    # I'm getting confused with register spills. Let me rewrite cleanly.

    # Actually let me just write a clean version.

    # Restart:
    # I already saved registers. Let me just reassign:
    # n in %r10, m in %r11, alpha in %xmm2, beta in %xmm3, C in %r12, A in %r13
    # Use %r14 for i, %r15 for j, %r9 for k
    # Use %r8, %rax, %rbx for temps

    # i loop
    movq    $0, %r14
.Louter2:
    cmpq    %r14, %r10
    jge     .Ldone2

    # j loop: j = 0 to i
    movq    $0, %r15
.Lmid2:
    cmpq    %r15, %r14
    jg      .Lnext_i2

    # Compute dot product of A[i,*] and A[j,*]
    # A[i] is at A + i*m*8, A[j] is at A + j*m*8

    # Compute pointer to A[i]
    movq    %r14, %r8
    imulq   %r11, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[i][0]

    # Compute pointer to A[j]
    movq    %r15, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = &A[j][0]

    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    pxor    %xmm4, %xmm4    # accumulator for first half
    pxor    %xmm5, %xmm5    # accumulator for second half (to allow 2x unroll)

    # Simple loop
    xorl    %ecx, %ecx
.Ldot2:
    cmpq    %r11, %rcx
    jge     .Ldotdone

    # Load A[i][k] and A[j][k]
    movsd   (%r8, %rcx, 8), %xmm6
    movsd   (%rax, %rcx, 8), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm4

    incq    %rcx
    jmp     .Ldot2

.Ldotdone:
    # Now xmm4 = dot product
    # Multiply by alpha
    mulsd   %xmm2, %xmm4

    # Load C[i][j]
    # C[i][j] is at C + i*n*8 + j*8
    movq    %r14, %r8
    imulq   %r10, %r8
    addq    %r15, %r8
    shlq    $3, %r8
    addq    %r12, %r8       # r8 = &C[i][j]

    movsd   (%r8), %xmm6
    mulsd   %xmm3, %xmm6    # beta * C[i][j]
    addsd   %xmm4, %xmm6    # + alpha * dot
    movsd   %xmm6, (%r8)

    # Next j
    incq    %r15
    jmp     .Lmid2

.Lnext_i2:
    incq    %r14
    jmp     .Louter2

.Ldone2:
    addq    $0, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
