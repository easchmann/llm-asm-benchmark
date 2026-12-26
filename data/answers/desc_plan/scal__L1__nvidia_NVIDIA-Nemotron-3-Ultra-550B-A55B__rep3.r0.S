.section .text
.globl scal
.type scal, @function
scal:
    # RDI = n (long)
    # XMM0 = a (double)
    # RSI = x (double*)

    vbroadcastsd %xmm0, %ymm0      # Broadcast scalar a to all 4 lanes of YMM0

    mov %rsi, %rax                 # RAX = current pointer into x
    mov %rdi, %rcx                 # RCX = n
    shr $2, %rcx                   # RCX = n / 4 (number of 4-element vectors)

    test %rcx, %rcx
    jz 1f                          # Skip vector loop if n < 4

.vector_loop:
    vmovupd (%rax), %ymm1          # Load 4 doubles (32 bytes) from x
    vmulpd %ymm0, %ymm1, %ymm1     # Multiply by a: YMM1 = YMM1 * YMM0
    vmovupd %ymm1, (%rax)          # Store 4 doubles back to x
    add $32, %rax                  # Advance pointer by 32 bytes
    dec %rcx
    jnz .vector_loop

1:  # Scalar cleanup for remainder elements (n % 4)
    and $3, %rdi                   # RDI = n % 4 (remainder count)
    test %rdi, %rdi
    jz 2f                          # Skip if no remainder

.scalar_loop:
    vmovsd (%rax), %xmm1           # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1     # Multiply by a: XMM1 = XMM1 * XMM0
    vmovsd %xmm1, (%rax)           # Store 1 double back
    add $8, %rax                   # Advance pointer by 8 bytes
    dec %rdi
    jnz .scalar_loop

2:
    vzeroupper                     # Avoid AVX-SSE transition penalty for caller
    ret

.size scal, .-scal
