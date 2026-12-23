.globl scal
.type scal, @function

scal:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    #
    # Multiply each x[i] by a in place.

    mov     %rdi, %rcx          # rcx = counter = n
    test    %rcx, %rcx
    jle     .Ldone              # n <= 0 (though spec says n >= 1)

    # Process 2 doubles at a time using SSE2.
    # First handle any odd remainder.

    test    %rcx, $1
    jne     .Lhandle_odd

    # n is even, go straight to loop.
    jmp     .Lloop_sse

.Lhandle_odd:
    # Handle the single first element
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    add     $8, %rsi
    sub     $1, %rcx
    test    %rcx, %rcx
    je      .Ldone
    jmp     .Lloop_sse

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

.Ldone:
    ret

.size scal, .-scal
