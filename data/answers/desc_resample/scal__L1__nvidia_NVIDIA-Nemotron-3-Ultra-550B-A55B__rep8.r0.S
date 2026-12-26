.section .text
.globl scal
.type scal, @function
scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)

    # Broadcast scalar 'a' to all lanes of YMM0 (4 doubles) and XMM0 (2 doubles)
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm0, %xmm0

    # Compute number of 4-element iterations
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4
    jz .Lremainder          # If n < 4, skip vector loop

.Lvec_loop:
    vmovupd (%rsi), %ymm1           # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1      # Multiply by a
    vmovupd %ymm1, (%rsi)           # Store 4 doubles (unaligned)
    add $32, %rsi                   # Advance pointer by 4 * 8 bytes
    dec %rcx
    jnz .vec_loop

.Lremainder:
    # Handle remaining 0-3 elements
    and $3, %rdi            # rdi = n % 4
    jz .Ldone               # No remainder

    cmp $2, %rdi
    jb .Lscalar1            # If 1 element remaining

    # Process 2 elements with SSE (128-bit)
    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (%rsi)
    add $16, %rsi
    sub $2, %rdi
    je .Ldone

.Lscalar1:
    # Process final element with scalar SSE
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

.Ldone:
    vzeroupper              # Clean upper YMM state for ABI compliance
    ret

.size scal, .-scal
