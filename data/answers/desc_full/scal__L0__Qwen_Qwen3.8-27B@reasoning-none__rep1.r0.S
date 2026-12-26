    .file   "scal.S"
    .text
    .globl  scal
    .type   scal, @function
scal:
    # System V calling convention:
    # %rdi = n (long)
    # %xmm0 = a (double)
    # %rsi = x (double *)
    # Return: void

    # We need to multiply each element of x by a, in place.
    # Loop through n elements.
    # Since n is at least 1, we don't need to handle the empty case.

    # Use a loop that processes elements one by one (or use unrolling/vectorization).
    # For simplicity and correctness, let's do a simple scalar loop first,
    # but we can use SSE to multiply by loading the scalar into an xmm register.
    #
    # Actually, we can use SSE to load 'a' and multiply with each element.
    # But since 'a' is a scalar double, we can keep it in %xmm0 and use it directly.
    #
    # Let's use a simple loop with SSE:
    #   - Load x[i] from memory
    #   - Multiply by a (in %xmm0)
    #   - Store back to x[i]
    #   - Increment i
    #   - Repeat until i == n

    # Save registers if needed. We'll use %rax, %rcx, and %xmm0 (which already has 'a').
    # %rsi = x pointer
    # %rdi = n
    # %xmm0 = a

    # We need to be careful: after the loop, we should not clobber important registers.
    # %rsi, %rdi, %rdx, %rcx, %rax, %r8-r11 are caller-saved.
    # %xmm0-xmm7 are caller-saved.
    # We use %rax for loop counter, %rcx for pointer arithmetic if needed.

    # Let's use:
    # %rcx = loop counter (0 to n-1)
    # %r8 = current pointer into x
    # %xmm0 = a (already set)

    movq    %rdi, %rcx       # rcx = n (number of elements)
    movq    %rsi, %r8        # r8 = pointer to x
    # %xmm0 already contains 'a'

    # If n == 0, we would skip, but problem says n >= 1.

    # We can use a loop that does one element at a time using SSE scalar multiply.
    # Or we can unroll a bit for performance, but let's keep it simple.

    # Actually, we can use _mm_mul_sd or in assembly: mulsd %xmm0, %xmm1
    # Let's do:
    #   for each i:
    #       movsd (%r8), %xmm1
    #       mulsd %xmm0, %xmm1
    #       movsd %xmm1, (%r8)
    #       addq $8, %r8
    #       decq %rcx
    #       jnz loop

    # But we can also just multiply in place without extra move:
    #   movsd (%r8), %xmm1
    #   mulsd %xmm0, %xmm1
    #   movsd %xmm1, (%r8)
    # This works.

    # Let's write the loop:

.L_loop:
    cmpq    $0, %rcx
    je      .L_done

    movsd   (%r8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)
    addq    $8, %r8
    decq    %rcx
    jmp     .L_loop

.L_done:
    ret

    .size   scal, .-scal
    .section .note.GNU-stack, "", @progbits
