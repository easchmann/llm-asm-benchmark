.text
.global axpy
.type axpy, @function
axpy:
    # System V AMD64 ABI register usage:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double*)
    # RDX = y (double*)

    # Check if n <= 0 (though problem says n >= 1, good practice)
    test    %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' (in xmm0) to all lanes of ymm0 (AVX2)
    vbroadcastsd    %xmm0, %ymm0          # ymm0 = [a, a, a, a]

    # Setup pointers and loop counter
    mov     %rdi, %rax            # rax = n
    mov     %rdx, %r8             # r8 = y (destination)
    mov     %rsi, %r9             # r9 = x (source)
    
    # Calculate number of full vectors (4 doubles per YMM): n / 4
    shr     $2, %rax              # rax = n / 4
    jz      .Lscalar_loop         # If n < 4, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%r9), %ymm1
    # Load 4 doubles from y
    vmovupd (%r8), %ymm2
    # Multiply x * a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Add to y
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%r8)

    # Increment pointers by 32 bytes (4 * 8)
    add     $32, %r8
    add     $32, %r9
    dec     %rax
    jnz     .Lvector_loop

    # Handle remainder (n % 4)
    mov     %rdi, %rax
    and     $3, %rax
    jz      .Lend

.Lscalar_loop:
    # Process remaining 1, 2, or 3 elements using scalar SSE2
    # 'a' is in xmm0 (low qword)
    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r8), %xmm1
    movsd   %xmm1, (%r8)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size axpy, .-axpy
