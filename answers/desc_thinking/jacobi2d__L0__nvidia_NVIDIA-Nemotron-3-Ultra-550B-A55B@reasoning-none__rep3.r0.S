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

    vmovsd .LC0(%rip), %xmm0
    vmovapd %xmm0, %ymm0
    vpermilpd $0, %ymm0, %ymm0   # broadcast 0.2 to all 4 lanes

    movq %r13, %r8
    shlq $3, %r8          # n * 8 (bytes per row)

.Louter_loop:
    decq %r12
    js .Lexit

    # First kernel: A -> B
    xorq %rax, %rax       # i = 1
    incq %rax
.Li_loop1:
    leaq (%r14,%rax,8), %rsi      # A + i*n (bytes)
    leaq (%r15,%rax,8), %rdi      # B + i*n (bytes)
    addq %r8, %rsi        # A + (i+1)*n (row below)
    subq %r8, %rdi        # B + (i-1)*n (row above) - wait, we need row pointers
    # Better: keep row pointers in registers
    # Let's restart the inner loop with clear register allocation

    # Actually, let's use a cleaner approach:
    # %rsi = A + i*n, %rdi = B + i*n
    # %r9  = A + (i-1)*n, %r10 = A + (i+1)*n
    # %r11 = B + (i-1)*n (not needed for first kernel)
    # For first kernel: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])

    movq %r14, %rsi       # A base
    movq %r15, %rdi       # B base
    leaq (%rsi,%rax,8), %rsi  # A + i*n
    leaq (%rdi,%rax,8), %rdi  # B + i*n
    leaq (%rsi,%r8), %r10     # A + (i+1)*n
    leaq (%rsi,-%r8), %r9     # A + (i-1)*n

    # j from 1 to n-2
    # We'll process 4 elements at a time (AVX2, 256-bit = 4 doubles)
    movq %r13, %rcx
    subq $2, %rcx         # n-2 elements per row
    xorq %rdx, %rdx       # j offset = 0 corresponds to j=1

.Lj_loop1:
    # Load A[i][j:j+3] at %rsi + %rdx*8
    vmovupd (%rsi,%rdx,8), %ymm1      # center
    vmovupd -8(%rsi,%rdx,8), %ymm2    # left (j-1)
    vmovupd 8(%rsi,%rdx,8), %ymm3     # right (j+1)
    vmovupd (%r9,%rdx,8), %ymm4       # up (i-1)
    vmovupd (%r10,%rdx,8), %ymm5      # down (i+1)

    vaddpd %ymm2, %ymm1, %ymm1        # center + left
    vaddpd %ymm3, %ymm1, %ymm1        # + right
    vaddpd %ymm4, %ymm1, %ymm1        # + up
    vaddpd %ymm5, %ymm1, %ymm1        # + down
    vmulpd %ymm0, %ymm1, %ymm1        # * 0.2

    vmovupd %ymm1, (%rdi,%rdx,8)      # store to B

    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .Lj_loop1

    # Handle remainder (n-2 not multiple of 4)
    movq %r13, %rcx
    subq $2, %rcx
    andq $3, %rcx         # remainder
    jz .Li_inc1
    movq %r13, %rdx
    subq $2, %rdx         # last j index (j = n-2)
    subq %rcx, %rdx       # starting j for remainder
    # process scalar
.Lrem1:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd -8(%rsi,%rdx,8), %xmm2
    vmovsd 8(%rsi,%rdx,8), %xmm3
    vmovsd (%r9,%rdx,8), %xmm4
    vmovsd (%r10,%rdx,8), %xmm5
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

    # Second kernel: B -> A
    xorq %rax, %rax
    incq %rax             # i = 1
.Li_loop2:
    movq %r15, %rsi       # B base
    movq %r14, %rdi       # A base
    leaq (%rsi,%rax,8), %rsi  # B + i*n
    leaq (%rdi,%rax,8), %rdi  # A + i*n
    leaq (%rsi,%r8), %r10     # B + (i+1)*n
    leaq (%rsi,-%r8), %r9     # B + (i-1)*n

    movq %r13, %rcx
    subq $2, %rcx
    xorq %rdx, %rdx

.Lj_loop2:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd -8(%rsi,%rdx,8), %ymm2
    vmovupd 8(%rsi,%rdx,8), %ymm3
    vmovupd (%r9,%rdx,8), %ymm4
    vmovupd (%r10,%rdx,8), %ymm5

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
    vmovsd (%r9,%rdx,8), %xmm4
    vmovsd (%r10,%rdx,8), %xmm5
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
    .long 0x3fc99999  # 0.2 in double

.size jacobi2d, .-jacobi2d
