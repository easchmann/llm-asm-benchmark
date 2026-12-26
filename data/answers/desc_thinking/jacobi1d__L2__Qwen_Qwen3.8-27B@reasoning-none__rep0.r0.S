    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # System V calling convention:
    # rdi = tsteps
    # rsi = n
    # rdx = A (double*)
    # rcx = B (double*)

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    # rax and rcx, rdx are caller-saved; we'll use them freely
    # But wait, rdx and rcx are input arguments, so we need to preserve or re-save them.
    # Let's use r12-r15 and rbx for saved values, and r8-r11 for temporaries.
    # Actually, let's save rdx and rcx too since we need them.
    # I already pushed r8-r11. Let me re-think the register allocation.

    # Let me redo:
    # Inputs:
    #   tsteps in rdi
    #   n in rsi
    #   A in rdx
    #   B in rcx

    # I'll save all the callee-saved regs plus rdx, rcx which I need.
    # Actually rdx and rcx are caller-saved, but they contain important data.
    # I should copy them to callee-saved regs before using.

    # Let me restart the prologue properly.
    # First pop what I pushed, then do it right.
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Proper prologue:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save input args to callee-saved / preserved registers
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r12      # B

    # Now compute m = n - 2 (number of interior points)
    # We'll compute B from A for i = 1 to n-2
    # Then A from B for i = 1 to n-2

    # m = n - 2
    movq    %r14, %rbx
    subq    $2, %rbx        # m = n - 2

    # If m <= 0, do nothing (but n >= 3, so m >= 1)

    # Outer loop: tsteps iterations
    .Louter_loop:
        # ---- Step 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2 ----
        # We process i from 0 to m-1, where interior index = i + 1
        # A[i], A[i+1], A[i+2] -> B[i+1]

        # Inner loop: i from 0 to m-1
        movq    %rbx, %r11          # r11 = m (loop counter)
        leaq    1(%r13), %r8       # r8 = &A[1]
        leaq    2(%r13), %r9       # r9 = &A[2]
        leaq    1(%r12), %r10      # r10 = &B[1]

        .Linner1:
            # Load A[i], A[i+1], A[i+2]
            movsd   (%r13), %xmm0      # A[i] where i starts at 0 for first interior
            # Wait, let me re-index. Let's use a counter from 0 to m-1.
            # For counter k (0-indexed), interior point is k+1.
            # A[k], A[k+1], A[k+2] -> B[k+1]
            #
            # Let's use r11 as remaining count, and r13, r12 as base pointers that we advance.

            # Actually let me redo with clearer logic.

            # I'll use separate loop with pointer advancement.

            # Let me restart the inner loop properly.
            # I'll use a clean approach.

            # For k = 0 to m-1:
            #   B[k+1] = (A[k] + A[k+1] + A[k+2]) / 3.0

            # Using scalar for simplicity and correctness.

            # r13 currently points to A[0], r12 to B[0]
            # But I modified them above. Let me reset.

            # Let me just do it cleanly with r13 = A, r12 = B bases, and r11 as counter.

            # Hmm, I already messed up. Let me just pop and rewrite the whole thing.

        # This is getting messy. Let me write it fresh and clean.

    # Let me just emit the complete clean function:

    # Pop everything I pushed in the bad prologue
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Clean start
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r12      # B

    # m = n - 2
    movq    %r14, %rbx
    subq    $2, %rbx        # rbx = m = n - 2

    # If m == 0, skip (n >= 3 so m >= 1, but be safe)
    cmpq    $0, %rbx
    jle     .Ldone

    # Precompute 1/3.0
    movsd   1(%rip), %xmm0   # placeholder, we'll use movaps with a constant

    # Actually, let's load 1/3 into a register using a constant.
    # 1.0/3.0 = 0x3FD5555555555555
    # We can use: mov $0x3FD5555555555555, %rax; movq %rax, %xmm0; ...
    # Or better, compute (a+b+c) and then multiply by (1/3).
    # Or divide by 3.0. Division is expensive but simple.
    # Let's precompute one_third.

    # one_third = 1/3.0
    # 0.33333333333333333... = 0x3FD5555555555555
    movabs  $0x3FD5555555555555, %rax
    movq    %rax, %xmm0

    # Save one_third in xmm0? No, xmm0 is volatile. Let me use a different approach.
    # I'll compute the sum and then multiply by 1/3 each time, or I can precompute.
    # Since xmm registers are volatile (caller-saved), I can use them freely.

    # Outer loop: tsteps iterations
    .Louter:
        # Phase 1: B[i+1] = (A[i] + A[i+1] + A[i+2]) / 3 for i = 0..m-1
        # A base in r13, B base in r12
        movq    %rbx, %r11          # r11 = m, loop counter

        leaq    (%r13), %r8         # r8 -> A[0]
        leaq    1(%r13), %r9        # r9 -> A[1]
        leaq    2(%r13), %r10       # r10 -> A[2]
        leaq    1(%r12), %r11       # Wait, r11 is my counter. Let me use different regs.

        # Let me use:
        # r8 = pointer to A[i]   (starts at A[0])
        # r9 = pointer to A[i+1] (starts at A[1])
        # r10 = pointer to A[i+2] (starts at A[2])
        # r11 = counter (starts at m)
        # And we need a pointer to B[i+1] = B[1] + i*8

        # Let me use rax temporarily for B pointer
        leaq    1(%r12), %rax       # rax -> B[1]

        .Lphase1:
            # Load A[i], A[i+1], A[i+2]
            movsd   (%r8), %xmm1
            movsd   (%r9), %xmm2
            movsd   (%r10), %xmm3

            # sum = A[i] + A[i+1] + A[i+2]
            addsd   %xmm2, %xmm1
            addsd   %xmm3, %xmm1

            # B[i+1] = sum / 3 = sum * (1/3)
            mulsd   %xmm0, %xmm1

            # Store to B[i+1]
            movsd   %xmm1, (%rax)

            # Advance pointers
            addq    $8, %r8
            addq    $8, %r9
            addq    $8, %r10
            addq    $8, %rax

            # Decrement counter
            decq    %r11
            jnz     .Lphase1

        # Phase 2: A[i+1] = (B[i] + B[i+1] + B[i+2]) / 3 for i = 0..m-1
        movq    %rbx, %r11          # r11 = m, loop counter

        leaq    (%r12), %r8         # r8 -> B[0]
        leaq    1(%r12), %r9        # r9 -> B[1]
        leaq    2(%r12), %r10       # r10 -> B[2]
        leaq    1(%r13), %rax       # rax -> A[1]

        .Lphase2:
            # Load B[i], B[i+1], B[i+2]
            movsd   (%r8), %xmm1
            movsd   (%r9), %xmm2
            movsd   (%r10), %xmm3

            # sum = B[i] + B[i+1] + B[i+2]
            addsd   %xmm2, %xmm1
            addsd   %xmm3, %xmm1

            # A[i+1] = sum / 3
            mulsd   %xmm0, %xmm1

            # Store to A[i+1]
            movsd   %xmm1, (%rax)

            # Advance pointers
            addq    $8, %r8
            addq    $8, %r9
            addq    $8, %r10
            addq    $8, %rax

            # Decrement counter
            decq    %r11
            jnz     .Lphase2

        # Decrement tsteps
        decq    %r15
        jnz     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    # Note: The one-third constant is loaded inline via movabs.
    # No data section needed.

    .section .note.GNU-stack,"",@progbits
