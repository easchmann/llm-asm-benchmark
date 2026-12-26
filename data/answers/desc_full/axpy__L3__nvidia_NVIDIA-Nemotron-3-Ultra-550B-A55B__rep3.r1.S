.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0 using AVX1 instructions
    # xmm0 = a (input argument)
    vmovddup    %xmm0, %xmm1        # xmm1 = [a, a]
    vinsertf128 $0, %xmm1, %ymm0, %ymm0  # ymm0[127:0]   = [a, a]
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0[255:128] = [a, a]

    # Calculate vector iteration count (n / 4) and scalar remainder (n % 4)
    # rdi = n, rsi = x, rdx = y
    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (vector loop count)
    and     $3, %rdi              # rdi = n % 4 (scalar remainder)

    test    %rcx, %rcx
    jz      .Lscalar_loop         # Skip vector loop if n < 4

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

.p2align 4
.Lscalar_loop:
    # Handle remaining 0-3 elements with scalar code
    test    %rdi, %rdi
    jz      .Ldone

    movsd   (%rsi), %xmm1         # Load x[i]
    mulsd   %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd   (%rdx), %xmm1         # xmm1 += y[i]
    movsd   %xmm1, (%rdx)         # Store y[i]

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
