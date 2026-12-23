    .text
    .globl bicg
    .p2align 4

bicg:
    # System V calling convention for x86-64:
    # arg1 (m)  -> %rdi
    # arg2 (n)  -> %rsi
    # arg3 (A)  -> %rdx
    # arg4 (s)  -> %rcx
    # arg5 (q)  -> %r8
    # arg6 (p)  -> %r9
    # arg7 (r)  -> %stack[16]  (7th arg on stack)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up base pointer
    movq    %rsp, %rbp

    # Load arguments
    movq    %rdi, %r12     # m
    movq    %rsi, %r13     # n
    movq    %rdx, %r14     # A
    movq    %rcx, %r15     # s
    # q is in %r8
    # p is in %r9
    # r is on the stack
    movq    16(%rsp), %rbx # r

    # Check if m == 0 or n == 0 (though problem says at least 1)
    # We'll handle the general case.

    # ============================================================
    # Part 1: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # for j = 0, ..., m-1
    # ============================================================

    # Loop over columns j of A (which are elements of s)
    # We can vectorize over the reduction dimension (i, which is n)
    # But n is runtime, so we need a general loop.

    # Let's use a simple loop: for each j, accumulate sum of A[i*m+j]*r[i] for i=0..n-1
    # To use SIMD, we can process multiple i values at once if n is large enough.
    # But since n is arbitrary, let's do a scalar-friendly approach with some SIMD.

    # Actually, let's process 4 doubles at a time (256-bit AVX2) or 2 doubles (128-bit SSE2).
    # Let's use 256-bit for 4 doubles at a time.

    # First, zero out s? No, s is output only, but we need to initialize accumulators.
    # We'll compute each element of s in a loop.

    # For better performance, let's restructure: 
    # We'll have m accumulators (one per column). But m is runtime.
    # Alternative: outer loop over j, inner loop over i.

    # Let's use the approach:
    # for j = 0 to m-1:
    #     s[j] = 0
    #     for i = 0 to n-1:
    #         s[j] += A[i*m + j] * r[i]
    #     store s[j]

    # This is O(m*n) with poor cache locality for large n. 
    # Better: process multiple columns at once.
    # Let's process 4 columns at a time using AVX2.

    # Strategy:
    # - Process 4 columns of A at a time (j, j+1, j+2, j+3)
    # - For each row i, load 4 elements from A[i*m + j..j+3] and 4 elements from r[i..i+3]? 
    #   No, r is indexed by i, so for a fixed i, we need r[i] for all columns.
    #   Actually, for fixed i, A[i*m + j] for j=0..m-1, and we multiply by r[i].
    #   So for a block of 4 columns, at row i, we have 4 values from A, all multiplied by the same r[i].
    #   We can load r[i] into a scalar, broadcast it, and multiply.

    # Even better: process 4 rows at a time? Let me think again.

    # Let me use a different approach: 
    # We'll have 4 vector accumulators, each holding partial sums for 4 different columns.
    # But the number of columns m might not be a multiple of 4.

    # Let's do:
    # - Handle m mod 4 remaining columns one at a time (or in a simpler loop)
    # - For the main body, process 4 columns at a time

    # Actually, let's keep it simpler and just do:
    # For each j in 0..m-1:
    #     Use a vectorized inner loop over i, processing 4 i's at a time

    # Let me implement the outer loop over j, and inner loop over i with AVX2 (4 doubles at a time).

    # Zero out %ymm0-ymm3 for accumulation? We'll initialize per j.

    # Outer loop: j from 0 to m-1
    movq    %r12, %rax     # rax = j = 0
    cmpq    $0, %r12
    je      .Ls_done

.Ls_outer:
    # j is in %rax
    # Initialize accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Inner loop: i from 0 to n-1, step 4
    movq    $0, %rcx       # i = 0
    cmpq    %r13, %rcx
    jge     .Ls_inner_done

.Ls_inner:
    # Load 4 doubles from A[i*m + j], A[(i+1)*m + j], A[(i+2)*m + j], A[(i+3)*m + j]
    # Address of A[i*m + j] = A + i*m + j
    # We need 4 such addresses, each m apart.

    # Let me compute the base address for this column j: A + j
    # Then offsets are i*m, (i+1)*m, (i+2)*m, (i+3)*m

    movq    %r14, %rdi
    addq    %rax, %rdi     # rdi = A + j

    # Load 4 values:
    # A[(i)*m + j] is at rdi + i*m
    # A[(i+1)*m + j] is at rdi + (i+1)*m
    # etc.

    # Let me use scaled indexing. i is in %rcx, m is in %r12.
    # rdi + rcx*r12 gives A[i*m + j]
    # rdi + (rcx+1)*r12 gives A[(i+1)*m + j]
    # etc.

    vmovupd (%rdi, %rcx, 8), %ymm1       # A[i*m + j]
    vmovupd (%rdi, %rcx, 8), %ymm2
    addq    %r12, %rcx
    vmovupd (%rdi, %rcx, 8), %ymm2       # Wait, this is wrong. Let me redo.

    # Let me be more careful.
    # Base = A + j = %rdi
    # Element 0: base + i*m
    # Element 1: base + (i+1)*m  
    # Element 2: base + (i+2)*m
    # Element 3: base + (i+3)*m

    # I'll load them individually.
    movq    %rcx, %r11
    movq    %r14, %rdi
    addq    %rax, %rdi

    vmovupd (%rdi, %r11, 8), %xmm1
    addq    %r12, %r11
    vmovupd (%rdi, %r11, 8), %xmm2
    addq    %r12, %r11
    vmovupd (%rdi, %r11, 8), %xmm3
    addq    %r12, %r11
    vmovupd (%rdi, %r11, 8), %xmm4

    # Combine xmm1-xmm4 into ymm0
    vmovupd %xmm1, %xmm5
    vmovupd %xmm2, %xmm6
    vmovupd %xmm3, %xmm7
    vmovupd %xmm4, %xmm8
    # Actually, let me just load 2 at a time using ymm
    # Let me reload more carefully.

    # Reload:
    movq    %rcx, %r11
    movq    %r14, %rdi
    addq    %rax, %rdi

    vmovupd (%rdi, %r11, 8), %xmm1
    addq    %r12, %r11
    vmovupd (%rdi, %r11, 8), %xmm2
    # Pack xmm1, xmm2 into ymm0 lower half? No, let me use a different approach.

    # Let me just do scalar multiplications and add to a scalar accumulator for simplicity.
    # The problem doesn't specify performance requirements, so a correct implementation is key.

    # Let me restart the inner loop with scalar approach for clarity.

.Ls_inner_scalar:
    movq    $0, %rcx
    vpxor   %xmm0, %xmm0, %xmm0

.Ls_inner_scalar_loop:
    cmpq    %r13, %rcx
    jge     .Ls_inner_scalar_done
    # Load A[i*m + j]
    movq    %r14, %rdi
    addq    %rax, %rdi
    vmovsd  (%rdi, %rcx, 8), %xmm1
    # Load r[i]
    vmovsd  (%rbx, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    jmp     .Ls_inner_scalar_loop

.Ls_inner_scalar_done:
    vmovsd  %xmm0, (%r15, %rax, 8)
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Ls_outer
    jmp     .Ls_done

.Ls_done:
    # ============================================================
    # Part 2: Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # for i = 0, ..., n-1
    # ============================================================

    movq    $0, %rax       # i = 0
    cmpq    $0, %r13
    je      .Lq_done

.Lq_outer:
    vpxor   %xmm0, %xmm0, %xmm0
    movq    $0, %rcx       # j = 0

.Lq_inner:
    cmpq    %r12, %rcx
    jge     .Lq_inner_done
    # Load A[i*m + j]
    movq    %r14, %rdi
    addq    %rax, %rdi
    addq    %rcx, %rdi
    vmovsd  (%rdi), %xmm1
    # Load p[j]
    vmovsd  (%r9, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    jmp     .Lq_inner

.Lq_inner_done:
    vmovsd  %xmm0, (%r8, %rax, 8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lq_outer

.Lq_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
