.text
.globl scal
.type scal, @function

scal:
    # %rdi = n, %rsi = x, %xmm0 = a
    # Broadcast scalar a to all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # %rax = n & -4 (exclusive end index for vector loop)
    movq %rdi, %rax
    andq $-4, %rax

    # %rcx = element index i
    xorq %rcx, %rcx

    # Vector loop: process 4 doubles per iteration
    testq %rax, %rax
    jz .L_scalar

.L_vector:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jb .L_vector

# Scalar tail: process remaining 0-3 elements
.L_scalar:
    cmpq %rdi, %rcx
    jge .L_done

.L_scalar_loop:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    incq %rcx
    cmpq %rdi, %rcx
    jb .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size scal, .-scal
