.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Calculate vector iteration count (n / 4) and scalar remainder (n % 4)
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (number of 256-bit iterations)
    and     $3, %rdi              # rdi = n % 4 (scalar remainder)
    jz      .Lvec_check_done      # If n < 4, skip vector loop

    .p2align 4
.Lvec_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1         # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2         # ymm2 = y[i..i+3]

    # Compute y = a*x + y
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd  %ymm1, %ymm2, %ymm2   # ymm2 = y + a*x

    # Store result to y
    vmovupd %ymm2, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add     $32, %rsi
    add     $32, %rdx

    dec     %rcx
    jnz     .Lvec_loop

.Lvec_check_done:
    # Handle remaining 0-3 elements with scalar code
    test    %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    movsd   (%rsi), %xmm1         # Load x[i]
    mulsd   %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd   (%rdx), %xmm1         # xmm1 += y[i]
    movsd   %xmm1, (%rdx)         # Store y[i]

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
.size axpy, .-axpy
