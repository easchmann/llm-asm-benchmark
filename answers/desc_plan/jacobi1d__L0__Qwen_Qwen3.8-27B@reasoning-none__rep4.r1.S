    .text
    .globl jacobi1d
    .p2align 4

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Setup pointers
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    movq %rdx, %r14  # r14 = A
    movq %rcx, %r15  # r15 = B
    movq %rsi, %r12  # r12 = n
    movq %rdi, %r13  # r13 = tsteps

    # Precompute n-2
    movq %r12, %r8   # r8 = n
    subq $2, %r8     # r8 = n-2

    # Check if tsteps == 0
    testq %r13, %r13
    je .Lfinish

    # Initialize outer loop counter (remaining tsteps)
    movq %r13, %r9   # r9 = tsteps (remaining)

.Louter_loop:
    # Step 1: A -> B
    # Compute vector iterations and remainder
    movq %r8, %rax
    shrq $2, %rax        # rax = vec_iters = (n-2) / 4
    movq %r8, %rbx
    andq $3, %rbx        # rbx = rem = (n-2) % 4

    # Set up pointers for vector loop
    leaq 8(%r14), %r10   # r10 = src_mid (points to A[1])
    leaq 8(%r15), %r11   # r11 = dst_mid (points to B[1])

    # Vector loop A->B
    testq %rax, %rax
    je .Lscalar_AB_start
.Lvec_AB:
    # Load Left (src_mid - 8), Mid (src_mid), Right (src_mid + 8)
    vmovupd -8(%r10), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3

    # Sum: ymm1 = ymm1 + ymm2 + ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd .LC0, %ymm1, %ymm1

    # Store
    vmovupd %ymm1, (%r11)

    # Advance pointers
    addq $32, %r10
    addq $32, %r11

    decq %rax
    jne .Lvec_AB

.Lscalar_AB_start:
    # Scalar tail for A->B
    testq %rbx, %rbx
    je .Lscalar_AB_done
.Lscalar_AB_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    vmovsd -8(%r10), %xmm1
    vaddsd (%r10), %xmm1, %xmm1
    vaddsd 8(%r10), %xmm1, %xmm1
    vmulsd .LC0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)

    addq $8, %r10
    addq $8, %r11
    decq %rbx
    jne .Lscalar_AB_loop
.Lscalar_AB_done:

    # Step 2: B -> A
    movq %r8, %rax
    shrq $2, %rax        # rax = vec_iters
    movq %r8, %rbx
    andq $3, %rbx        # rbx = rem

    # Set up pointers
    leaq 8(%r15), %r10   # r10 = src_mid (B[1])
    leaq 8(%r14), %r11   # r11 = dst_mid (A[1])

    testq %rax, %rax
    je .Lscalar_BA_start
.Lvec_BA:
    vmovupd -8(%r10), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    vmulpd .LC0, %ymm1, %ymm1

    vmovupd %ymm1, (%r11)

    addq $32, %r10
    addq $32, %r11

    decq %rax
    jne .Lvec_BA

.Lscalar_BA_start:
    testq %rbx, %rbx
    je .Lscalar_BA_done
.Lscalar_BA_loop:
    vmovsd -8(%r10), %xmm1
    vaddsd (%r10), %xmm1, %xmm1
    vaddsd 8(%r10), %xmm1, %xmm1
    vmulsd .LC0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)

    addq $8, %r10
    addq $8, %r11
    decq %rbx
    jne .Lscalar_BA_loop
.Lscalar_BA_done:

    # Next outer loop iteration
    decq %r9
    jne .Louter_loop

.Lfinish:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
.LC0:
    .value .LC0, 0x555555553fd55555
    .value .LC0+8, 0x555555553fd55555
    .value .LC0+16, 0x555555553fd55555
    .value .LC0+24, 0x555555553fd55555
    .section .text
