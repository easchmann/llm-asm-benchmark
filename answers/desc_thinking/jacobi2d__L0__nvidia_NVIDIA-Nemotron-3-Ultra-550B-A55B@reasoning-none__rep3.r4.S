.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12       # tsteps
    movq %rsi, %r13       # n
    movq %rdx, %r14       # A
    movq %rcx, %r15       # B

    movq %r13, %rax       # n
    subq $2, %rax         # n-2
    cmpq $1, %rax
    jl .Lexit             # if n-2 < 1, no interior points

    # Broadcast 0.2 to all 4 lanes of %ymm0
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Precompute row stride in bytes: n * 8
    movq %r13, %r8
    shlq $3, %r8          # %r8 = n * 8
    negq %r8              # %r8 = -n * 8 (for negative offset addressing)

.Louter_loop:
    decq %r12
    js .Lexit

    # ==========================================
    # First kernel: A -> B
    # ==========================================
    movq $1, %rax         # i = 1
.Li_loop1:
    # Base pointers for current row i
    leaq (%r14,%rax,8), %rsi      # %rsi = A + i*n
    leaq (%r15,%rax,8), %rdi      # %rdi = B + i*n
    # Pointers for neighbor rows (using negative stride)
    leaq (%rsi,%r8), %r10         # %r10 = A + (i-1)*n
    leaq (%rsi,%r8,2), %r9        # %r9  = A + (i+1)*n

    movq %r13, %rcx
    subq $2, %rcx         # %rcx = n-2 (number of interior columns)
    xorq %rdx, %rdx       # %rdx = j offset (0-based, corresponds to j=1)

    # Vector loop: process 4 doubles per iteration
.Lj_loop1:
    vmovupd (%rsi,%rdx,8), %ymm1      # center A[i][j..j+3]
    vmovupd -8(%rsi,%rdx,8), %ymm2    # left   A[i][j-1..j+2]
    vmovupd 8(%rsi,%rdx,8), %ymm3     # right  A[i][j+1..j+4]
    vmovupd (%r10,%rdx,8), %ymm4      # up     A[i-1][j..j+3]
    vmovupd (%r9,%rdx,8), %ymm5       # down   A[i+1][j..j+3]

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1        # * 0.2

    vmovupd %ymm1, (%rdi,%rdx,8)      # store to B[i][j..j+3]

    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .Lj_loop1

    # Scalar remainder loop for (n-2) % 4 != 0
    movq %r13, %rcx
    subq $2, %rcx
    andq $3, %rcx         # %rcx = remainder count (0..3)
    jz .Li_inc1
    movq %r13, %rdx
    subq $2, %rdx         # %rdx = n-2 (last interior index)
    subq %rcx, %rdx       # %rdx = start index for remainder
.Lrem1:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd -8(%rsi,%rdx,8), %xmm2
    vmovsd 8(%rsi,%rdx,8), %xmm3
    vmovsd (%r10,%rdx,8), %xmm4
    vmovsd (%r9,%rdx,8), %xmm5
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .Lrem1

.Li_inc1:
    incq %rax
    cmpq %r13, %rax
    jl .Li_loop1          # while i < n-1 (i <= n-2)

    # ==========================================
    # Second kernel: B -> A
    # ==========================================
    movq $1, %rax         # i = 1
.Li_loop2:
    leaq (%r15,%rax,8), %rsi      # %rsi = B + i*n
    leaq (%r14,%rax,8), %rdi      # %rdi = A + i*n
    leaq (%rsi,%r8), %r10         # %r10 = B + (i-1)*n
    leaq (%rsi,%r8,2), %r9        # %r9  = B + (i+1)*n

    movq %r13, %rcx
    subq $2, %rcx
    xorq %rdx, %rdx

.Lj_loop2:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd -8(%rsi,%rdx,8), %ymm2
    vmovupd 8(%rsi,%rdx,8), %ymm3
    vmovupd (%r10,%rdx,8), %ymm4
    vmovupd (%r9,%rdx,8), %ymm5

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdi,%rdx,8)

    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .Lj_loop2

    movq %r13, %rcx
    subq $2, %rcx
    andq $3, %rcx
    jz .Li_inc2
    movq %r13, %rdx
    subq $2, %rdx
    subq %rcx, %rdx
.Lrem2:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd -8(%rsi,%rdx,8), %xmm2
    vmovsd 8(%rsi,%rdx,8), %xmm3
    vmovsd (%r10,%rdx,8), %xmm4
    vmovsd (%r9,%rdx,8), %xmm5
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .Lrem2

.Li_inc2:
    incq %rax
    cmpq %r13, %rax
    jl .Li_loop2

    jmp .Louter_loop

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x33333333
    .long 0x3fc99999  # 0.2 as double

.section .text
.size jacobi2d, . - jacobi2d
