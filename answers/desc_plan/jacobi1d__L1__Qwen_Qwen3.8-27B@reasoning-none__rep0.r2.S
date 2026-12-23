.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Arguments (System V ABI):
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    # Save caller-saved registers that we will clobber
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r15   # r15 = tsteps
    movq %rsi, %r14   # r14 = n
    movq %rdx, %rbx   # rbx = A_base
    movq %rcx, %r12   # r12 = B_base

    # Compute number of interior elements: n - 2
    leaq -2(%r14), %rcx  # rcx = n - 2 (interior count)

    # If no interior elements, just return (though n >= 3 guaranteed)
    testq %rcx, %rcx
    jle .Ldone

    # Load constant 1/3.0 into a YMM register for vector multiply
    # 1/3 = 0.333333333333333314829616256247390992939472198486328125
    # Hex: 0x3FC5555555555555
    vmovsd .Lconst_1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [1/3, 1/3, 1/3, 1/3]

    # Outer loop counter
    xorq %r9, %r9   # r9 = current step

.Lstep_loop:
    cmpq %r9, %r15
    jge .Ldone

    # ---- Forward sweep: A -> B ----
    # We compute B[1..n-2] from A[0..n-1]
    # For each i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    # Vector loop: process 4 elements at a time
    # We need to compute B[i] for i = 1, 2, ..., n-2
    # For a vector of 4 outputs B[i], B[i+1], B[i+2], B[i+3]:
    #   B[i]     = (A[i-1] + A[i]   + A[i+1]) / 3
    #   B[i+1]   = (A[i]   + A[i+1] + A[i+2]) / 3
    #   B[i+2]   = (A[i+1] + A[i+2] + A[i+3]) / 3
    #   B[i+3]   = (A[i+2] + A[i+3] + A[i+4]) / 3
    # 
    # We load:
    #   ymm1 = A[i-1], A[i], A[i+1], A[i+2]   (starting at A[i-1])
    #   ymm2 = A[i],   A[i+1], A[i+2], A[i+3] (starting at A[i])
    #   ymm3 = A[i+1], A[i+2], A[i+3], A[i+4] (starting at A[i+1])
    # 
    # Sum = ymm1 + ymm2 + ymm3
    # Store to B[i..i+3]
    #
    # Initial: i = 1, so we start with:
    #   src_ptr = A + 0  (i.e., A[i-1] = A[0])
    #   dst_ptr = B + 8  (i.e., B[i] = B[1])
    
    leaq (%rbx), %r8       # r8 = A (src_ptr, points to A[i-1] for i=1)
    leaq 8(%r12), %r13     # r13 = B + 8 (dst_ptr, points to B[1])
    movq %rcx, %r11        # r11 = remaining interior count

.Lfwd_vec_loop:
    cmpq $4, %r11
    jl .Lfwd_scalar_loop

    # Load three shifted vectors
    vmovupd 0(%r8), %ymm1       # A[i-1..i+2]
    vmovupd 8(%r8), %ymm2       # A[i..i+3]
    vmovupd 16(%r8), %ymm3      # A[i+1..i+4]

    # Compute sum
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, 0(%r13)

    # Advance pointers
    addq $32, %r8      # src_ptr += 4 doubles
    addq $32, %r13     # dst_ptr += 4 doubles
    subq $4, %r11      # remaining -= 4

    jmp .Lfwd_vec_loop

.Lfwd_scalar_loop:
    testq %r11, %r11
    jle .Lbwd_setup

    # Scalar: compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # r8 points to A[i-1], r13 points to B[i]
    movsd 0(%r8), %xmm1
    movsd 8(%r8), %xmm2
    movsd 16(%r8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .Lconst_1_3(%rip), %xmm1
    movsd %xmm1, 0(%r13)

    addq $8, %r8
    addq $8, %r13
    subq $1, %r11
    jmp .Lfwd_scalar_loop

.Lbwd_setup:
    # ---- Backward sweep: B -> A ----
    # We compute A[1..n-2] from B[0..n-1]
    # Same pattern as forward, just swap roles of A and B
    
    leaq (%r12), %r8        # r8 = B (src_ptr, points to B[i-1] for i=1)
    leaq 8(%rbx), %r13      # r13 = A + 8 (dst_ptr, points to A[1])
    movq %rcx, %r11         # r11 = remaining interior count

.Lbwd_vec_loop:
    cmpq $4, %r11
    jl .Lbwd_scalar_loop

    vmovupd 0(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd 16(%r8), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 0(%r13)

    addq $32, %r8
    addq $32, %r13
    subq $4, %r11
    jmp .Lbwd_vec_loop

.Lbwd_scalar_loop:
    testq %r11, %r11
    jle .Lstep_end

    movsd 0(%r8), %xmm1
    movsd 8(%r8), %xmm2
    movsd 16(%r8), %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd .Lconst_1_3(%rip), %xmm1
    movsd %xmm1, 0(%r13)

    addq $8, %r8
    addq $8, %r13
    subq $1, %r11
    jmp .Lbwd_scalar_loop

.Lstep_end:
    incq %r9
    jmp .Lstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lconst_1_3:
    .quad 0x3FC5555555555555  # 1/3.0
