.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers (System V AMD64 ABI)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (double*)
    # %rcx = B (double*)

    movq %rdi, %rbp          # %rbp = tsteps (loop counter)
    movq %rsi, %r15          # %r15 = n (element count)
    movq %rdx, %r12          # %r12 = A base pointer
    movq %rcx, %r13          # %r13 = B base pointer

    # Broadcast 1.0/3.0 to all lanes of YMM14
    vbroadcastsd .LC0(%rip), %ymm14

    # Precompute byte offsets for boundary checks
    # Interior indices are 1 to n-2.
    # Byte offset for index 1 is 8.
    # Last valid index for a 4-element (32-byte) vector store starting at idx i is i+3 <= n-2 -> i <= n-4.
    # Byte offset for i=n-4 is (n-4)*8 = 8*n - 32.
    # So vector loop runs while offset <= 8*n - 32.
    # Scalar loop runs while offset < 8*n - 8 (index n-1 is boundary, stop at n-2).
    
    leaq (%r15,%r15,4), %r14     # %r14 = n * 5
    shlq $3, %r14                # %r14 = n * 40 (8 * 5 * n) ... wait, simpler:
                                 # We need 8*n.
    movq %r15, %r14
    shlq $3, %r14                # %r14 = 8 * n (byte size of array)
    
    # Vector loop limit: 8*n - 32
    leaq -32(%r14), %rbx         # %rbx = vec_limit = 8*n - 32
    # Scalar loop limit: 8*n - 8
    leaq -8(%r14), %r14          # %r14 = scalar_limit = 8*n - 8

.align 16
.L_outer_loop:
    testq %rbp, %rbp
    jz .L_done

    # ---------------------------------------------------------
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Indices i = 1 .. n-2
    # ---------------------------------------------------------
    movq $8, %rcx                # %rcx = byte offset, start at index 1 (8 bytes)

.align 16
.L_step1_vec:
    cmpq %rbx, %rcx              # Compare offset with vec_limit (8*n - 32)
    jg .L_step1_scalar           # If offset > limit, goto scalar

    # Load A[i-1], A[i], A[i+1] (offsets -8, 0, +8 relative to %rcx)
    vmovupd (%r12,%rcx), %ymm0       # A[i]
    vmovupd -8(%r12,%rcx), %ymm1     # A[i-1]
    vmovupd 8(%r12,%rcx), %ymm2      # A[i+1]

    vaddpd %ymm1, %ymm0, %ymm0       # A[i-1] + A[i]
    vaddpd %ymm2, %ymm0, %ymm0       # + A[i+1]
    vmulpd %ymm14, %ymm0, %ymm0      # * (1/3)
    vmovupd %ymm0, (%r13,%rcx)       # Store B[i]

    addq $32, %rcx                   # Advance by 4 elements (32 bytes)
    jmp .L_step1_vec

.align 16
.L_step1_scalar:
    cmpq %r14, %rcx              # Compare offset with scalar_limit (8*n - 8)
    jge .L_step1_done            # If offset >= limit (i >= n-1), done

    # Clear destination registers to avoid upper-half garbage from previous vector ops
    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vxorpd %xmm2, %xmm2, %xmm2

    vmovsd (%r12,%rcx), %xmm0        # A[i]
    vmovsd -8(%r12,%rcx), %xmm1      # A[i-1]
    vmovsd 8(%r12,%rcx), %xmm2       # A[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0      # xmm14 holds 1/3 in low 64 bits
    vmovsd %xmm0, (%r13,%rcx)        # Store B[i]

    addq $8, %rcx
    jmp .L_step1_scalar

.L_step1_done:

    # ---------------------------------------------------------
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # Indices i = 1 .. n-2
    # ---------------------------------------------------------
    movq $8, %rcx                # Reset offset to index 1

.align 16
.L_step2_vec:
    cmpq %rbx, %rcx
    jg .L_step2_scalar

    vmovupd (%r13,%rcx), %ymm0       # B[i]
    vmovupd -8(%r13,%rcx), %ymm1     # B[i-1]
    vmovupd 8(%r13,%rcx), %ymm2      # B[i+1]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rcx)       # Store A[i]

    addq $32, %rcx
    jmp .L_step2_vec

.align 16
.L_step2_scalar:
    cmpq %r14, %rcx
    jge .L_step2_done

    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vxorpd %xmm2, %xmm2, %xmm2

    vmovsd (%r13,%rcx), %xmm0
    vmovsd -8(%r13,%rcx), %xmm1
    vmovsd 8(%r13,%rcx), %xmm2

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rcx)

    addq $8, %rcx
    jmp .L_step2_scalar

.L_step2_done:
    decq %rbp
    jnz .L_outer_loop

.L_done:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 32
.LC0:
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555
    .long 0x55555555
    .long 0x3FD55555

.section .text
.size jacobi1d, .-jacobi1d
