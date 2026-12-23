.globl scal
.type scal, @function

scal:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    #
    # We need to multiply each element x[i] by a, in place.

    # Save a in a register (xmm0 is caller-saved, but we can use it)
    # We'll use xmm0 to hold 'a' throughout.

    mov     %rdi, %rcx          # rcx = counter = n
    test    %rcx, %rcx
    jle     .Ldone              # n <= 0 (though spec says n >= 1)

    # We'll use a loop to process elements one by one.
    # For efficiency, we could vectorize, but let's keep it simple
    # and correct. Since the requirement allows SSE2/AVX, let's
    # vectorize with SSE2 (2 doubles per iteration) or AVX (4 doubles).

    # Let's use SSE2 for portability: process 2 doubles at a time.

    # First, handle any odd remainder so that n is even.
    test    %rcx, $1
    jne     .Lhandle_odd

    # Now process 2 doubles per iteration
    # We have n/2 iterations.

.Lloop_sse:
    # Load two doubles from x
    movapd  (%rsi), %xmm1
    # Multiply by a (in xmm0)
    mulpd   %xmm0, %xmm1
    # Store back
    movapd  %xmm1, (%rsi)
    # Advance pointer by 16 bytes
    add     $16, %rsi
    # Decrement counter by 2
    sub     $2, %rcx
    test    %rcx, %rcx
    jne     .Lloop_sse

    jmp     .Ldone

.Lhandle_odd:
    # Handle the single first element
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    # Advance pointer by 8 bytes
    add     $8, %rsi
    # Decrement counter by 1
    sub     $1, %rcx
    # Now rcx is even (or zero)
    test    %rcx, %rcx
    je      .Ldone
    jmp     .Lloop_sse

.Ldone:
    ret

.size scal, .-scal
