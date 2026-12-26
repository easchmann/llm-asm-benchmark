# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# void prefix_sum(long n, const long *a, long *out)
#
# Arguments (System V):
#   %rdi = n
#   %rsi = a (const long *)
#   %rdx = out (long *)

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Save n in %rcx
    movq    %rdi, %rcx
    # Pointers
    movq    %rsi, %r8           # %r8 = pointer to current a
    movq    %rdx, %r9           # %r9 = pointer to current out

    # Initialize scalar carry to 0
    xorq    %rax, %rax

    # If n <= 0, just return
    testq   %rdi, %rdi
    jle     .Ldone

    # Main AVX2 loop: process 8 elements at a time
    # Condition: at least 8 elements remaining (n - i >= 8)
    # %rcx holds i (elements processed so far)
    # %rdi holds n

    .Lvector_loop:
        # Check if at least 8 elements remain
        # n - i >= 8  =>  i <= n - 8
        movq    %rdi, %r11      # %r11 = n
        subq    $8, %r11        # %r11 = n - 8
        cmpq    %rcx, %r11
        ja      .Ltail_scalar   # if i > n - 8, go to scalar tail
        # (or je: if i == n - 8, we still have exactly 8, so process)
        # Actually: if i <= n - 8, we have at least 8 elements.
        # Let's re-check: we want to process while (n - i >= 8) i.e. i <= n - 8.
        # So if i <= n - 8, do vector step.

        # Load 8 longs from a
        vmovupd %ymm0, (%r8)

        # Broadcast carry (in %rax) to all lanes
        vbroadcastq %ymm1, %rax
        vaddq     %ymm0, %ymm1, %ymm0

        # Inclusive prefix sum within the 8 lanes:
        # Step 1: shift left by 1 lane (8 bytes), add
        vpslldq   $8,  %ymm0, %ymm1
        vaddq     %ymm0, %ymm1, %ymm0

        # Step 2: shift left by 2 lanes (16 bytes), add
        vpslldq   $16, %ymm0, %ymm1
        vaddq     %ymm0, %ymm1, %ymm0

        # Step 3: shift left by 4 lanes (32 bytes), add
        vpslldq   $32, %ymm0, %ymm1
        vaddq     %ymm0, %ymm1, %ymm0

        # Store result to out
        vmovupd   %ymm0, (%r9)

        # Extract last lane (lane 7) as new carry
        # Lane 7 is in the high 128-bit part, lane 1 of that.
        vextracti128 $1, %ymm0, %xmm1
        vpextrq     $1, %xmm1, %rax

        # Advance pointers and counter
        addq    $64, %r8        # 8 * 8 bytes
        addq    $64, %r9
        addq    $8,  %rcx

        jmp     .Lvector_loop

    .Ltail_scalar:
        # Process remaining elements one by one
        .Lscalar_loop:
            cmpq    %rcx, %rdi
            jge     .Ldone

            # Load a[i]
            movq    (%r8), %r10

            # Add carry
            addq    %rax, %r10

            # Store to out[i]
            movq    %r10, (%r9)

            # Update carry
            movq    %r10, %rax

            # Advance
            incq    %rcx
            addq    $8, %r8
            addq    $8, %r9

            jmp     .Lscalar_loop

    .Ldone:
        ret
    .size prefix_sum, .-prefix_sum
