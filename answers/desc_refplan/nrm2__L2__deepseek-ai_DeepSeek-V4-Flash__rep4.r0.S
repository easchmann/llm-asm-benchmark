    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V x86-64: n in rdi, x in rsi
    # returns sqrt(sum(x[i]^2)) in xmm0

    # Clear vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of elements for vector loop: n & ~3 (i.e., floor(n/4)*4)
    mov %rdi, %rax
    and $-4, %rax

    # Vector loop
    xor %rcx, %rcx          # i = 0
    test %rax, %rax
    jz .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1     # square them
    vaddpd %ymm1, %ymm0, %ymm0     # add to accumulator
    add $4, %rcx
    cmp %rax, %rcx
    jl .L_vector_loop

    # Reduce the 4 lanes in ymm0 to a single double
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # low += high
    vmovhlps %xmm0, %xmm0, %xmm1    # higher 64 bits (upper lane)
    vaddsd %xmm1, %xmm0, %xmm0      # low lane += upper lane

    # Now xmm0 contains the partial sum of squares in its low lane

.L_scalar_loop:
    cmp %rdi, %rcx          # i < n ?
    jge .L_done

    # scalar tail: xmm0 += x[i]^2
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_scalar_loop

.L_done:
    # Take square root of the accumulated sum
    sqrtsd %xmm0, %xmm0
    vzeroupper              # avoid AVX-SSE transition penalties
    ret
    .size nrm2, .-nrm2
