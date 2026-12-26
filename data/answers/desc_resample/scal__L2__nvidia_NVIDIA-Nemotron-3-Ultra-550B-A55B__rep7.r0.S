.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # If n < 4, jump to scalar remainder loop
    cmp $3, %rdi
    jbe .L_remainder

    # Vector loop: process 4 doubles (32 bytes) per iteration
    mov %rdi, %rcx        # Copy n to rcx
    shr $2, %rcx          # rcx = n / 4

.L_vector_loop:
    vmovupd (%rsi), %ymm1         # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1    # Multiply by scalar broadcast
    vmovupd %ymm1, (%rsi)         # Store 4 doubles (unaligned)
    add $32, %rsi                 # Advance pointer
    dec %rcx
    jne .L_vector_loop

    # Handle remainder elements (n % 4)
    and $3, %rdi                  # rdi = n % 4
    jz .L_done

.L_remainder:
    # Scalar cleanup loop for 1, 2, or 3 elements
    # xmm0 still holds 'a' in low 64 bits
.L_scalar_loop:
    vmovsd (%rsi), %xmm1          # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1    # Multiply low 64 bits
    vmovsd %xmm1, (%rsi)          # Store 1 double
    add $8, %rsi
    dec %rdi
    jne .L_scalar_loop

.L_done:
    vzeroupper                    # Clean upper YMM state for ABI compliance
    ret

.size scal, .-scal
