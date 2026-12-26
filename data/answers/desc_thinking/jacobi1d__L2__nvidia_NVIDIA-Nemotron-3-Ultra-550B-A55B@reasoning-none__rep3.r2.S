.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Function prologue: save callee-saved registers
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
    movq %rdx, %r10         # r10 = A
    movq %rcx, %r11         # r11 = B

    # Check if n < 3 (no interior points to process)
    cmpq $3, %r9
    jl .Ldone

    # Check if tsteps == 0
    testq %r8, %r8
    jz .Ldone

    # Precompute constant 1/3 in ymm0 (4 doubles)
    vmovsd .LC1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = [1/3, 1/3, 1/3, 1/3]

    movq %r8, %rbx                  # rbx = remaining tsteps

.Louter_loop:
    # ============================================================
    # Step 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # Source: A (r10), Destination: B (r11)
    # Interior indices: 1 to n-2 (inclusive). Count = n-2.
    # ============================================================

    # Setup pointers for vector loop (process 4 doubles per iteration)
    # rdi = &A[i-1] (left), starts at A[0]
    # rsi = &A[i]   (curr), starts at A[1]
    # rax = &A[i+1] (right), starts at A[2]
    # rdx = &B[i]   (dst), starts at B[1]
    movq %r10, %rdi
    leaq 8(%r10), %rsi
    leaq 16(%r10), %rax
    leaq 8(%r11), %rdx

    # rcx = number of vector iterations = (n-2) / 4
    movq %r9, %rcx
    subq $2, %rcx           # n - 2
    shrq $2, %rcx           # / 4
    testq %rcx, %rcx
    jz .Lscalar_A_to_B

.Lvec_A_to_B:
    # Load 4 elements each from left, curr, right
    vmovupd (%rdi), %ymm1   # A[i-1 ... i+2]
    vmovupd (%rsi), %ymm2   # A[i ... i+3]
    vmovupd (%rax), %ymm3   # A[i+1 ... i+4]

    # Sum = left + curr + right
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd %ymm0, %ymm1, %ymm1

    # Store to B[i ... i+3]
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
    # Total interior count = n-2. Vector processed = 4 * original_rcx.
    # Remainder = (n-2) % 4.
    movq %r9, %rcx
    subq $2, %rcx           # n - 2
    andq $3, %rcx           # % 4
    testq %rcx, %rcx
    jz .LA_to_B_done

.Lscalar_A_to_B_loop:
    # rsi points to A[i], rdx points to B[i]
    vmovsd -8(%rsi), %xmm1  # A[i-1]
    vmovsd (%rsi), %xmm2    # A[i]
    vmovsd 8(%rsi), %xmm3   # A[i+1]

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%rdx)    # B[i]

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_A_to_B_loop

.LA_to_B_done:
    # ============================================================
    # Step 2: Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # Source: B (r11), Destination: A (r10)
    # Interior indices: 1 to n-2 (inclusive).
    # ============================================================

    # Setup pointers for vector loop
    # rdi = &B[i-1] (left), starts at B[0]
    # rsi = &B[i]   (curr), starts at B[1]
    # rax = &B[i+1] (right), starts at B[2]
    # rdx = &A[i]   (dst), starts at A[1]
    movq %r11, %rdi
    leaq 8(%r11), %rsi
    leaq 16(%r11), %rax
    leaq 8(%r10), %rdx

    # rcx = number of vector iterations = (n-2) / 4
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
    # Function epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC1_3:
    .long 0x3fd55555  # Low 32 bits of 1.0/3.0 double
    .long 0x3fe55555  # High 32 bits of 1.0/3.0 double
.size .LC1_3, 8

.section .text
.size jacobi1d, .-jacobi1d
