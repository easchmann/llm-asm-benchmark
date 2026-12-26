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

    # Initialize outer loop counter (t)
    # We will use a decrementing counter for tsteps to avoid extra increment logic
    # Actually, standard loop:
    #   for t=0; t<tsteps; t++
    # We can just use r9 as counter starting from 0? Or use a countdown.
    # Let's use r9 as remaining steps.
    movq %r13, %r9   # r9 = tsteps (remaining)

    # Load constant 1/3.0 into ymm0
    # 0x3FD5555555555555
    movl $0x55555555, %eax
    movl $0x3fd5, %ecx
    # Pack into 64-bit
    shlq $32, %rcx
    orq %rcx, %rax
    # Store to stack or use a constant? 
    # Better to use a static constant in the data section or just move immediate into xmm and broadcast.
    # Let's use a local stack variable or just load immediate.
    # VMOVDQU can't load immediate.
    # We can use a global const or just compute once.
    # Let's put it in a local variable on the stack? Or just use a register pair.
    # Actually, `vmovapd` from memory is fast. But we need the memory.
    # Let's use a hidden constant? No, we can just do:
    #   movsd 1/3.0 -> xmm0
    #   vbroadcastsd xmm0 -> ymm0
    # But we need the 1/3.0 value.
    # We can create it in the data section.

    # Alternative: Use `vfmadd`? No, let's stick to plan.
    # Let's allocate 32 bytes on stack for the constant and pointers if needed?
    # Actually, we can just use a .section for constants.
    
    # Let's use a global constant for 1/3.0
    # We will reference .LC0

    # Initialize outer loop
.Louter_loop:
    # Step 1: A -> B
    # Compute vector iterations and remainder
    # count = n-2 (in r8)
    movq %r8, %rax       # rax = count
    andq $-4, %rax       # rax = count & ~3 = count * (count/4) ? No.
    # count / 4 = (count - (count % 4)) / 4
    # Easier: 
    #   vec_iters = count >> 2
    #   rem = count & 3
    movq %r8, %rax
    shrl $2, %rax        # rax = vec_iters
    movq %r8, %rbx
    andq $3, %rbx        # rbx = rem

    # Set up pointers for vector loop
    # src_mid = A + 1 (byte offset 8)
    # dst_mid = B + 1 (byte offset 8)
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

    # Sum
    vaddpd %ymm2, %ymm1
    vaddpd %ymm3, %ymm1

    # Multiply by 1/3
    vmulpd .LC0, %ymm1

    # Store
    vmovupd %ymm1, (%r11)

    # Advance pointers
    addq $32, %r10
    addq $32, %r11

    decq %rax
    jne .Lvec_AB

.Lscalar_AB_start:
    # Scalar tail for A->B
    # r10 and r11 are already pointing to the next element (index 1 + 4*vec_iters)
    testq %rbx, %rbx
    je .Lscalar_AB_done
.Lscalar_AB_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # i is current index. r10 -> A[i], r11 -> B[i]
    vmovsd -8(%r10), %xmm1   # A[i-1]
    vaddsd (%r10), %xmm1     # + A[i]
    vaddsd 8(%r10), %xmm1    # + A[i+1]
    vmulsd .LC0+8(%rip), %xmm1 # * 1/3 (Note: .LC0 is 256-bit, first 64 bits is 1/3, next 64 is 1/3)
    vmovsd %xmm1, (%r11)

    addq $8, %r10
    addq $8, %r11
    decq %rbx
    jne .Lscalar_AB_loop
.Lscalar_AB_done:

    # Step 2: B -> A
    # Compute vector iterations and remainder (same as before, count is n-2)
    movq %r8, %rax
    shrl $2, %rax        # rax = vec_iters
    movq %r8, %rbx
    andq $3, %rbx        # rbx = rem

    # Set up pointers
    # Source is now B, Destination is now A
    # src_mid = B + 1
    # dst_mid = A + 1
    leaq 8(%r15), %r10   # r10 = src_mid (B[1])
    leaq 8(%r14), %r11   # r11 = dst_mid (A[1])

    testq %rax, %rax
    je .Lscalar_BA_start
.Lvec_BA:
    vmovupd -8(%r10), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3

    vaddpd %ymm2, %ymm1
    vaddpd %ymm3, %ymm1

    vmulpd .LC0, %ymm1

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
    vaddsd (%r10), %xmm1
    vaddsd 8(%r10), %xmm1
    vmulsd .LC0+8(%rip), %xmm1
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
