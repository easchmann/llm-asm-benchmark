.section .text
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
# x[i] = a * x[i] for i = 0 ... n-1

scal:
    # Broadcast scalar 'a' to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute n/4 (rcx) and n%4 (rdx)
    movq %rdi, %rcx
    shrq $2, %rcx               # rcx = (unsigned)n / 4
    movq %rdi, %rdx
    andq $3, %rdx               # rdx = n & 3

    # Main vectorized loop: process 4 doubles per iteration
    testq %rcx, %rcx
    jz .Lscalar_loop            # if fewer than 4 elements, skip

    xorq %rax, %rax             # loop counter i = 0
.Lvector_loop:
    vmovupd (%rsi), %ymm2       # load 4 doubles
    vmulpd %ymm2, %ymm1, %ymm2  # ymm2 = ymm2 * a
    vmovupd %ymm2, (%rsi)       # store result
    addq $32, %rsi              # advance pointer by 32 bytes
    incq %rax
    cmpq %rcx, %rax
    jb .Lvector_loop

.Lscalar_loop:
    # Handle remaining 0-3 elements
    testq %rdx, %rdx
    jz .Ldone

.Lscalar_one:
    vmovsd (%rsi), %xmm2        # load one double
    vmulsd %xmm0, %xmm2, %xmm2  # xmm2 = xmm2 * a
    vmovsd %xmm2, (%rsi)        # store result
    addq $8, %rsi               # advance pointer
    decq %rdx
    jnz .Lscalar_one

.Ldone:
    vzeroupper                  # clear upper bits of ymm registers
    ret

.size scal, .-scal

.section .note.GNU-stack,"",@progbits
