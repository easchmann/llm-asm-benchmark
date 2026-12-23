.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Function prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r8          # r8 = tsteps
    movq %rsi, %r9          # r9 = n
    movq %rdx, %r10         # r10 = A (src/dst)
    movq %rcx, %r11         # r11 = B (src/dst)

    # Check if n < 3 (no interior points to process)
    cmpq $3, %r9
    jl .Ldone

    # Check if tsteps == 0
    testq %r8, %r8
    jz .Ldone

    # Precompute constant 1/3
    vmovss .LC1_3(%rip), %xmm0
    vbroadcastss %xmm0, %ymm0       # ymm0 = [1/3, 1/3, 1/3, 1/3]

    movq %r8, %rbx                  # rbx = remaining tsteps

.Louter_loop:
    # Pointers for A->B step
    # A is in r10, B is in r11
    leaq 8(%r10), %rsi              # rsi = &A[1] (src_curr)
    movq %r10, %rdi                 # rdi = &A[0] (src_left)
    leaq 16(%r10), %rax             # rax = &A[2] (src_right)
    leaq 8(%r11), %rdx              # rdx = &B[1] (dst)

    # Loop count for vectorized part: (n-2) / 4
    movq %r9, %rcx
    subq $2, %rcx                   # rcx = n - 2
    shrq $2, %rcx                   # rcx = (n-2)/4
    testq %rcx, %rcx
    jz .Lscalar_A_to_B

.Lvec_A_to_B:
    # Load A[i-1], A[i], A[i+1]
    vmovupd (%rdi), %ymm1           # left
    vmovupd (%rsi), %ymm2           # curr
    vmovupd (%rax), %ymm3           # right

    # Sum = left + curr + right
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd %ymm0, %ymm1, %ymm1

    # Store to B[i]
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 4 elements (32 bytes)
    addq $32, %rdi
    addq $32, %rsi
    addq $32, %rax
    addq $32, %rdx

    decq %rcx
    jnz .Lvec_A_to_B

.Lscalar_A_to_B:
    # Remainder loop for A->B (handles last 1, 2, or 3 elements)
    movq %r9, %rcx
    subq $2, %rcx                   # rcx = n - 2 (total interior count)
    andq $3, %rcx                   # rcx = remainder count
    testq %rcx, %rcx
    jz .LA_to_B_done

.Lscalar_A_to_B_loop:
    vmovsd -8(%rsi), %xmm1          # A[i-1]
    vmovsd (%rsi), %xmm2            # A[i]
    vmovsd 8(%rsi), %xmm3           # A[i+1]

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_A_to_B_loop

.LA_to_B_done:
    # Pointers for B->A step
    # B is now in r11 (updated), A is in r10 (to be updated)
    leaq 8(%r11), %rsi              # rsi = &B[1] (src_curr)
    movq %r11, %rdi                 # rdi = &B[0] (src_left)
    leaq 16(%r11), %rax             # rax = &B[2] (src_right)
    leaq 8(%r10), %rdx              # rdx = &A[1] (dst)

    # Loop count for vectorized part
    movq %r9, %rcx
    subq $2, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .Lscalar_B_to_A

.Lvec_B_to_A:
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmovupd (%rax), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx)

    addq $32, %rdi
    addq $32, %rsi
    addq $32, %rax
    addq $32, %rdx

    decq %rcx
    jnz .Lvec_B_to_A

.Lscalar_B_to_A:
    movq %r9, %rcx
    subq $2, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .LB_to_A_done

.Lscalar_B_to_A_loop:
    vmovsd -8(%rsi), %xmm1
    vmovsd (%rsi), %xmm2
    vmovsd 8(%rsi), %xmm3

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_B_to_A_loop

.LB_to_A_done:
    decq %rbx
    jnz .Louter_loop

.Ldone:
    # Function epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 4
.LC1_3:
    .long 0x3eaaaaab  # 1.0/3.0 in IEEE 754 single precision
.size .LC1_3, 4

.section .text
.size jacobi1d, .-jacobi1d
