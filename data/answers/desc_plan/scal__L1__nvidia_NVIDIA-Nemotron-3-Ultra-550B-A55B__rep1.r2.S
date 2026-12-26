.code64
.text
.globl scal
.type scal, @function
scal:
    # Broadcast scalar 'a' (in %xmm0) to all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute number of 256-bit vectors (n/4) and remainder (n%4)
    movq %rdi, %rax        # %rax = n
    movq %rax, %rcx
    shrq $2, %rcx          # %rcx = n / 4
    andq $3, %rax          # %rax = n % 4

    # Vectorized loop: process 4 doubles per iteration
    testq %rcx, %rcx
    je .Lrem_loop

.Lvec_loop:
    vmovupd (%rsi), %ymm1       # load 4 doubles (unaligned)
    vmulpd %ymm1, %ymm0, %ymm1  # multiply by broadcasted a (ymm1 = ymm1 * ymm0)
    vmovupd %ymm1, (%rsi)       # store back
    addq $32, %rsi              # advance pointer by 4*8 bytes
    decq %rcx
    jne .Lvec_loop

# Remainder loop: process 0-3 remaining doubles
.Lrem_loop:
    testq %rax, %rax
    je .Ldone
    vmovsd (%rsi), %xmm1        # load one double
    vmulsd %xmm1, %xmm0, %xmm1  # multiply by scalar a (xmm1 = xmm1 * xmm0)
    vmovsd %xmm1, (%rsi)        # store back
    addq $8, %rsi
    decq %rax
    jne .Lrem_loop

.Ldone:
    ret

.size scal, .-scal
