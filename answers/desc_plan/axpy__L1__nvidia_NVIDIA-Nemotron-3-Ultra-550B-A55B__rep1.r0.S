.section .text
.global axpy
.type axpy, @function

axpy:
    # rdi = n (element count)
    # xmm0 = a (scalar multiplier)
    # rsi = x (input array)
    # rdx = y (input/output array)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Compute vector iteration count (n / 4) and remainder (n % 4)
    mov     %rdi, %rax
    shr     $2, %rax            # rax = n / 4
    and     $3, %rdi            # rdi = n % 4 (remainder 0..3)
    mov     %rax, %rcx          # rcx = vector loop counter
    test    %rcx, %rcx
    jz      .Lscalar_loop       # Skip vector loop if n < 4

.Lvector_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1       # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2       # ymm2 = y[i..i+3]

    # ymm1 = a * x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1

    # ymm1 = a*x[i..i+3] + y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1

    # Store result back to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add     $32, %rsi
    add     $32, %rdx

    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    # Scalar remainder loop (0..3 iterations)
    test    %rdi, %rdi
    jz      .Ldone

.Lscalar_iter:
    # Load x[i] and y[i]
    movsd   (%rsi), %xmm1       # xmm1 = x[i]
    mulsd   %xmm0, %xmm1        # xmm1 = a * x[i]  (xmm0 still holds scalar a)
    addsd   (%rdx), %xmm1       # xmm1 += y[i]
    movsd   %xmm1, (%rdx)       # y[i] = xmm1

    # Advance pointers by 8 bytes (1 double)
    add     $8, %rsi
    add     $8, %rdx

    dec     %rdi
    jnz     .Lscalar_iter

.Ldone:
    # Clear upper YMM state to avoid AVX-SSE transition penalty
    vzeroupper
    ret

.size axpy, .-axpy
