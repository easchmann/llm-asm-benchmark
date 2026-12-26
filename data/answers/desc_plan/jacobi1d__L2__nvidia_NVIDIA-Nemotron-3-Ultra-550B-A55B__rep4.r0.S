.section .rodata
.align 8
one_third:
    .double 0.33333333333333331483   # 1.0/3.0

.section .text
.align 16
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment per plan
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Load constant 1/3 into ymm3 (broadcast to 4 lanes)
    vmovq   one_third(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Outer loop over time steps
.outer_loop:
    # ------------------------------------------------------------
    # Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # src = r14 (A), dst = r15 (B)
    # ------------------------------------------------------------
    movq    %r14, %rsi          # rsi = src base (A)
    movq    %r15, %rdi          # rdi = dst base (B)
    call    .inner_loop_body    # inlined via call to local label (actually jump)
    # We'll use a local subroutine-like approach with jumps to avoid code duplication
    # but the plan says "inlined twice". Since we can't call, we'll duplicate the code.
    # However, using a local label and jumping to it twice is fine as long as we don't use 'call'.
    # Let me restructure: use a macro-like approach with labels and jumps.
    # Actually, the plan says "call_inner_loop is not a function call; the inner loop code is inlined twice".
    # So I will write the inner loop code twice, once for A->B and once for B->A.
    # But to avoid duplication in source, I can use a local label and jump to it, then jump back.
    # However, that requires saving return address. Simpler: just duplicate the block in assembly.
    # Given the complexity, I'll write the inner loop as a macro using .macro but GAS macros are fine.
    # But the output must be a single .S file. I'll just write the inner loop twice with labels.

    # Instead, I'll implement the inner loop as a block of code and jump to it from two places.
    # Use a technique: jump to common code, and have two return labels.
    # But that's messy. Let's just write the inner loop twice as per plan "inlined twice".
    # I'll write a macro for the inner loop.

    # Wait, the plan says: "call_inner_loop is not a function call; the inner loop code is inlined twice with RSI/RDI set to the appropriate source/destination."
    # So I should emit the inner loop code two times in the assembly.
    # I'll do that by writing the inner loop logic twice, with different labels.

    # Actually, looking at the plan again, it shows pseudocode with "call_inner_loop". In the implementation, I'll write the inner loop code twice.
    # Let me write the first inner loop (A->B) here, then the second (B->A) after.

    # ---------- FIRST INNER LOOP: A -> B ----------
    # rsi = r14 (A), rdi = r15 (B)
    movq    %r14, %rsi
    movq    %r15, %rdi

    # Compute vector and scalar counts
    movq    %r13, %rax          # rax = n
    subq    $2, %rax            # rax = n-2
    movq    %rax, %r10          # r10 = n-2
    shrq    $2, %rax            # rax = (n-2)/4
    movq    %rax, %rcx          # rcx = vector loop count
    andq    $3, %r10            # r10 = remainder (0-3)

    # Set up pointers for vector loop
    # r8 = src (points to A[i-1] for current i, starts at A[0] for i=1)
    # r9 = dst (points to B[i], starts at B[1] = B+8)
    movq    %rsi, %r8
    leaq    8(%rdi), %r9

    # Vector loop
    testq   %rcx, %rcx
    jz      .Lvec_done_1
.Lvec_loop_1:
    vmovupd (%r8), %ymm0                # A[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1               # A[i   .. i+3]
    vmovupd 16(%r8), %ymm2              # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)                # store to B[i .. i+3]
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .Lvec_loop_1
.Lvec_done_1:

    # Scalar remainder loop
    movq    %r10, %rcx                  # rcx = remainder count
    testq   %rcx, %rcx
    jz      .Lscalar_done_1
.Lscalar_loop_1:
    vmovsd  (%r8), %xmm0                # A[i-1]
    vaddsd  8(%r8), %xmm0, %xmm0        # + A[i]
    vaddsd  16(%r8), %xmm0, %xmm0       # + A[i+1]
    vmulsd  %xmm3, %xmm0, %xmm0         # * 1/3
    vmovsd  %xmm0, (%r9)                # B[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_loop_1
.Lscalar_done_1:

    # ---------- SECOND INNER LOOP: B -> A ----------
    # rsi = r15 (B), rdi = r14 (A)
    movq    %r15, %rsi
    movq    %r14, %rdi

    # Compute vector and scalar counts (same n)
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r10
    shrq    $2, %rax
    movq    %rax, %rcx
    andq    $3, %r10

    movq    %rsi, %r8
    leaq    8(%rdi), %r9

    testq   %rcx, %rcx
    jz      .Lvec_done_2
.Lvec_loop_2:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .Lvec_loop_2
.Lvec_done_2:

    movq    %r10, %rcx
    testq   %rcx, %rcx
    jz      .Lscalar_done_2
.Lscalar_loop_2:
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_loop_2
.Lscalar_done_2:

    # End of outer loop iteration
    decq    %r12
    jnz     .outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
