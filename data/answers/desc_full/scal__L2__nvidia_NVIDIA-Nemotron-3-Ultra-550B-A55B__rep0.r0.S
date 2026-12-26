.section .text
.globl scal
.type scal, @function
.align 16
scal:
    # rdi = n (length)
    # xmm0 = a (scalar)
    # rsi = x (vector pointer)

    # Broadcast scalar 'a' to all 4 lanes of YMM0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    # Duplicate scalar 'a' to both lanes of XMM1 for 128-bit remainder handling
    vmovddup %xmm0, %xmm1

    # Main vector loop: process 4 doubles (32 bytes) per iteration
    mov %rdi, %rcx
    shr $2, %rcx              # rcx = n / 4
    jz .Lremainder            # Skip vector loop if n < 4

.Lvec_loop:
    vmovupd (%rsi), %ymm2     # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm2, %ymm2 # Multiply by scalar
    vmovupd %ymm2, (%rsi)     # Store 4 doubles
    add $32, %rsi             # Advance pointer by 32 bytes
    dec %rcx
    jnz .Lvec_loop

.Lremainder:
    # Handle remaining 0-3 elements
    and $3, %rdi              # rdi = n % 4
    jz .Ldone                 # No remainder

    # Handle 2 elements (if 2 or 3 remaining)
    cmp $2, %rdi
    jb .Lscalar_1             # Jump if only 1 element remaining

    vmovupd (%rsi), %xmm2     # Load 2 doubles
    vmulpd %xmm1, %xmm2, %xmm2 # Multiply by scalar (duplicated in xmm1)
    vmovupd %xmm2, (%rsi)     # Store 2 doubles
    add $16, %rsi
    je .Ldone                 # Done if exactly 2 remaining

.Lscalar_1:
    # Handle final single element
    vmovsd (%rsi), %xmm2      # Load 1 double
    vmulsd %xmm0, %xmm2, %xmm2 # Multiply by scalar (low 64 bits of xmm0)
    vmovsd %xmm2, (%rsi)      # Store 1 double

.Ldone:
    vzeroupper                # Clear upper YMM state for ABI compatibility
    ret

.size scal, .-scal
