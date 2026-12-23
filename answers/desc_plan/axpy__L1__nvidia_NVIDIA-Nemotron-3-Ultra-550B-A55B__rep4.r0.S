.section .text
.globl axpy
.type axpy, @function

axpy:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (const double*)
    # RDX = y (double*)

    # Broadcast scalar a to all four lanes of YMM0
    vbroadcastsd    %xmm0, %ymm0

    # Compute main loop iteration count (n / 4) in RCX
    mov     %rdi, %rcx
    shr     $2, %rcx

    # Compute remainder (n % 4) in RDI
    and     $3, %rdi

    # Main AVX2 loop: process 4 doubles (32 bytes) per iteration
.Lloop:
    test    %rcx, %rcx
    jz      .Lremainder

    vmovupd (%rsi), %ymm1          # Load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1    # Multiply by a
    vaddpd  (%rdx), %ymm1, %ymm1   # Add y
    vmovupd %ymm1, (%rdx)          # Store to y

    add     $32, %rsi              # Advance x pointer
    add     $32, %rdx              # Advance y pointer
    dec     %rcx
    jnz     .Lloop

# Remainder handling (0 to 3 elements)
.Lremainder:
    test    %rdi, %rdi
    jz      .Lend

    # Process 2 elements if remainder >= 2
    cmp     $2, %rdi
    jl      .Lrem1

    vmovupd (%rsi), %xmm1          # Load 2 doubles from x
    vmulpd  %xmm0, %xmm1, %xmm1    # Multiply by a (xmm0 has a in both lanes)
    vaddpd  (%rdx), %xmm1, %xmm1   # Add y
    vmovupd %xmm1, (%rdx)          # Store to y

    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rdi

# Process last element if remainder == 1
.Lrem1:
    cmp     $1, %rdi
    jne     .Lend

    movsd   (%rsi), %xmm1          # Load 1 double from x
    mulsd   %xmm0, %xmm1           # Multiply by a (low 64 bits of xmm0)
    addsd   (%rdx), %xmm1          # Add y
    movsd   %xmm1, (%rdx)          # Store to y

.Lend:
    ret

.size axpy, .-axpy
