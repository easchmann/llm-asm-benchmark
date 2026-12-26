.text
.globl scal
.type scal, @function
scal:
    # RDI = n (long), XMM0 = a (double), RSI = x (double*)
    # Broadcast scalar 'a' to all four lanes of YMM1 for vector loop
    vbroadcastsd %xmm0, %ymm1
    # Keep a copy in XMM1 for scalar remainder loop (use vmovapd to avoid operand mismatch)
    vmovapd %xmm0, %xmm1

    # Compute vector iteration count (n / 4) in RCX
    movq %rdi, %rcx
    shrq $2, %rcx           # rcx = n >> 2

    # Compute remainder count (n % 4) in RAX
    movq %rdi, %rax
    andq $3, %rax           # rax = n & 3

    # Vector loop: process 4 doubles per iteration
    testq %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm0           # load 4 doubles (unaligned)
    vmulpd %ymm1, %ymm0, %ymm0      # multiply by broadcasted a
    vmovupd %ymm0, (%rsi)           # store back
    addq $32, %rsi                  # advance pointer by 4*8 = 32 bytes
    decq %rcx
    jnz .Lvector_loop

    # Scalar remainder loop: process 1-3 remaining elements
.Lscalar_loop:
    testq %rax, %rax
    jz .Ldone

.Lscalar_loop_body:
    vmovsd (%rsi), %xmm0            # load one double
    vmulsd %xmm1, %xmm0, %xmm0      # multiply by a (in xmm1)
    vmovsd %xmm0, (%rsi)            # store back
    addq $8, %rsi                   # advance pointer by 8 bytes
    decq %rax
    jnz .Lscalar_loop_body

.Ldone:
    ret

.size scal, .-scal
