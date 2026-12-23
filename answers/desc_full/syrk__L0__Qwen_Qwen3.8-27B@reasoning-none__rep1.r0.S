# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C is an n x n matrix stored row-major.
# A is an n x m matrix stored row-major.
# We update the lower triangle of C (j <= i):
#   C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
# for all 0 <= j <= i < n.
#
# System V ABI for x86-64:
#   arg1: %rdi = n
#   arg2: %rsi = m
#   arg3: %rdx = alpha (as bits, but passed in %xmm0 for double? No, let's check)
#
# Actually, for C linkage on x86-64 Linux:
#   First 6 integer/pointer args in: %rdi, %rsi, %rdx, %rcx, %r8, %r9
#   But double is 8 bytes, so it could go in an integer register.
#   However, the System V ABI says floating-point arguments are passed in XMM registers
#   if there are enough of them. Let me re-check.
#
# Actually, the rule is:
#   Arguments are passed in the order given.
#   Integer/pointer args go in %rdi, %rsi, %rdx, %rcx, %r8, %r9
#   Floating-point (XMM) args go in %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
#   But the assignment is based on the type: integer-like args fill integer registers first,
#   and FP args fill XMM registers first.
#
# Wait, let me be more precise. The System V AMD64 ABI:
#   "The first 8 bytes of an argument are placed in the register specified by the argument
#    number, unless the argument is a struct or union."
#   
#   For scalar types:
#   - Integer or pointer type: integer register
#   - Floating-point type (float, double): XMM register
#   
#   Arguments are numbered starting from 1.
#   The first integer/pointer argument goes to %rdi, second to %rsi, etc.
#   The first floating-point argument goes to %xmm0, second to %xmm1, etc.
#
# So for syrk(long n, long m, double alpha, double beta, double *C, const double *A):
#   n    -> %rdi  (1st int/ptr)
#   m    -> %rsi  (2nd int/ptr)
#   alpha -> %xmm0 (1st FP)
#   beta  -> %xmm1 (2nd FP)
#   C     -> %rdx  (3rd int/ptr)
#   A     -> %rcx  (4th int/ptr)
#
# Let's verify: 6 args, 2 FP (alpha, beta), 4 int/ptr (n, m, C, A).
# Integer/ptr order: n, m, C, A -> %rdi, %rsi, %rdx, %rcx
# FP order: alpha, beta -> %xmm0, %xmm1
#
# This matches.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C
    # %rcx = A

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Also save XMM registers that are callee-saved? 
    # In System V ABI, %xmm0-%xmm5 are caller-saved, %xmm6-%xmm15 are callee-saved.
    # We'll use %xmm0-%xmm5 as needed; they are caller-saved so we don't need to save/restore
    # unless we're modifying them and the caller expects them preserved. But the caller
    # doesn't expect %xmm0-%xmm5 to be preserved after a call. So we can use them freely.
    # However, if we use %xmm6-%xmm15, we need to save/restore. Let's try to stick to %xmm0-%xmm5.

    # Move arguments to more convenient registers
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = m
    movq    %rdx, %r14     # r14 = C pointer
    movq    %rcx, %r15     # r15 = A pointer

    # Load alpha and beta into XMM registers (they're already in %xmm0 and %xmm1)
    # But let's move them to registers we'll keep for the inner loop
    movsd   %xmm0, %xmm2   # xmm2 = alpha
    movsd   %xmm1, %xmm3   # xmm3 = beta

    # Main loop: for i = 0 to n-1
    xorq    %rax, %rax     # rax = i (loop index)

.L_outer_loop:
    cmpq    %rax, %r12
    jge     .L_done

    # i = %rax
    # Row i of C: &C[i*n] = r14 + rax * r12
    # Row i of A: &A[i*m] = r15 + rax * r13

    # Compute base pointers
    movq    %rax, %rbx
    imulq   %r12, %rbx     # rbx = i * n
    leaq    (%r14, %rbx), %r14   # r14 = &C[i][0] (but we need to preserve original C... let's use different regs)
    
    # Actually, let me reorganize. Let me use:
    # r12 = n, r13 = m, r14 = C base, r15 = A base
    # rax = i
    # rbx = i * n (offset into C)
    # rcx = i * m (offset into A)  -- but rcx is used for A base... let me rename

    # Let me use a cleaner approach:
    # r12 = n
    # r13 = m  
    # r14 = C
    # r15 = A
    # rax = i
    # rbx = i*n
    # rcx = i*m
    # rdx = pointer to C[i][0]
    # rsi = pointer to A[i][0]

    # Recompute: we overwrote r14. Let me fix.

    # Actually, let me restart the register usage more carefully.

    # Let me just redo this section:

    # First, let me save the original C and A pointers properly.
    # I'll use r14 for C base and r15 for A base throughout.

    # For iteration i (in %rax):
    # C_i = r14 + i*n
    # A_i = r15 + i*m

    movq    %rax, %rbx
    imulq   %r12, %rbx        # rbx = i * n
    leaq    (%r14, %rbx), %rdx   # rdx = &C[i][0]

    movq    %rax, %rcx
    imulq   %r13, %rcx        # rcx = i * m
    leaq    (%r15, %rcx), %rsi   # rsi = &A[i][0]

    # Step 1: Multiply C[i][0..i] by beta
    # for j = 0 to i: C[i][j] *= beta
    # C[i][j] is at rdx + j*8
    movq    %rax, %rcx        # rcx = i, will use as j upper bound
    xorq    %r8, %r8          # r8 = j
.L_scale_loop:
    cmpq    %r8, %rcx
    jg      .L_scale_done
    # rdx + r8*8
    movsd   8*(%rdx, %r8, 1), %xmm4
    mulsd   %xmm3, %xmm4      # xmm4 *= beta
    movsd   %xmm4, 8*(%rdx, %r8, 1)
    incq    %r8
    jmp     .L_scale_loop
.L_scale_done:

    # Step 2: for k = 0 to m-1:
    #   for j = 0 to i:
    #       C[i][j] += alpha * A[i][k] * A[j][k]
    #
    # A[i][k] is at rsi + k*8
    # A[j][k] is at A + j*m + k = r15 + j*m + k

    xorq    %r8, %r8          # r8 = k
.L_k_loop:
    cmpq    %r8, %r13
    jge     .L_k_done

    # Load A[i][k]
    movsd   8*(%rsi, %r8, 1), %xmm5    # xmm5 = A[i][k]
    # Multiply by alpha: xmm5 = A[i][k] * alpha
    mulsd   %xmm2, %xmm5                # xmm5 = A[i][k] * alpha

    # Inner loop over j = 0 to i
    movq    %rax, %rcx        # rcx = i (upper bound for j)
    xorq    %r9, %r9          # r9 = j
.L_j_loop:
    cmpq    %r9, %rcx
    jg      .L_j_done

    # A[j][k] is at A + j*m + k = r15 + r9*r13 + r8
    # We need r9 * r13
    movq    %r9, %r10
    imulq   %r13, %r10        # r10 = j * m
    # Offset = r10 + r8
    # Address = r15 + (r10 + r8) * 8? No, r10 is in elements, so byte offset = (r10 + r8) * 8
    # Actually, r10 = j*m (element index), r8 = k (element index within the row)
    # So element index = r10 + r8
    # Byte offset = 8 * (r10 + r8)
    
    # Let me compute the address:
    movq    %r15, %r11
    leaq    (%r11, %r10, 8), %r11   # r11 = A + j*m*8
    addq    %r8, %r10                 # r10 = j*m + k (wait, r8 is in %r8, and we're using %r10 for j*m)
    # Hmm, let me be more careful.

    # Let me recompute:
    # r9 = j
    # r8 = k  
    # r13 = m
    # Element index in A for A[j][k] = j*m + k
    # We need: j*m + k
    # Let t = j*m
    # element = t + k
    # byte_offset = 8 * element
    # addr = r15 + byte_offset

    movq    %r9, %r10
    imulq   %r13, %r10    # r10 = j * m
    addq    %r8, %r10     # r10 = j * m + k
    leaq    (%r15, %r10, 8), %r11   # r11 = &A[j][k]

    # Load A[j][k]
    movsd   (%r11), %xmm4
    # xmm4 = A[j][k] * (A[i][k] * alpha)
    mulsd   %xmm5, %xmm4

    # Add to C[i][j] at rdx + j*8
    movsd   8*(%rdx, %r9, 1), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 8*(%rdx, %r9, 1)

    incq    %r9
    jmp     .L_j_loop
.L_j_done:
    incq    %r8
    jmp     .L_k_loop
.L_k_done:

    # Next i
    incq    %rax
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
