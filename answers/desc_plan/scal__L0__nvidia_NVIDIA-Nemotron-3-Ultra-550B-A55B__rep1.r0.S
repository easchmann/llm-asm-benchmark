# void scal(long n, double a, double *x)
# Scales the vector x of length n by scalar a in place.
# x has n elements, n >= 1.
# System V AMD64 ABI: RDI = n, RSI = x, XMM0 = a

.section .text
.globl scal
.type scal, @function
scal:
    # Broadcast scalar a (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector iteration count (n / 4) in rax
    mov %rdi, %rax
    shr $2, %rax          # rax = n >> 2

    # Compute remainder count (n % 4) in rcx
    mov %rdi, %rcx
    and $3, %rcx          # rcx = n & 3

    # Vector loop: process 4 doubles (32 bytes) per iteration
    test %rax, %rax
    jz 1f                 # skip vector loop if rax == 0

2:  # vector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1    # ymm1 = ymm0 * ymm1 (broadcast multiply)
    vmovupd %ymm1, (%rsi)         # store 4 doubles back to x
    add $32, %rsi                 # advance pointer by 32 bytes (4 doubles)
    dec %rax
    jnz 2b

    # Scalar loop: process remaining 0-3 doubles
1:  test %rcx, %rcx
    jz 3f                 # skip scalar loop if rcx == 0

4:  # scalar_loop:
    vmovsd (%rsi), %xmm1          # load 1 double
    vmulsd %xmm0, %xmm1, %xmm1    # multiply by a (low 64 bits of xmm0)
    vmovsd %xmm1, (%rsi)          # store 1 double
    add $8, %rsi                  # advance pointer by 8 bytes
    dec %rcx
    jnz 4b

3:  # done:
    ret

.size scal, .-scal
