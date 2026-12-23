    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Save callee-saved registers we use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up constants
    vbroadcastsd .L_third(%rip), %ymm15   # ymm15 = 1/3 in each lane

    # Compute n-2 (range of i: 1 .. n-2), and n-3 for vector loops
    lea -2(%rsi), %r8        # r8 = n-2
    lea -3(%rsi), %r9        # r9 = n-3 (last vector index)

    # Check if we have at least 8 elements to use vector loop
    cmp $8, %r8
    jl .L_scalar_only

    # Process vector chunks of 8 doubles
    xor %r10, %r10           # t = 0
.L_time_loop:
    # --- B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    # i from 1 to n-2, vectorized
    xor %r11, %r11           # i = 0 (as vector index offset)
    # First handle scalar until aligned to 8 (i=1..7) if needed
    mov $1, %r12             # scalar index start
    cmp $8, %r8
    jl .L_B_scalar_only

.L_B_vector_loop:
    # Load A[i-1..i+6], A[i..i+7], A[i+1..i+8] as vectors
    vmovupd (%rdx, %r12, 8), %ymm0      # A[i-1] .. A[i+6]
    vmovupd 8(%rdx, %r12, 8), %ymm1     # A[i] .. A[i+7]
    vmovupd 16(%rdx, %r12, 8), %ymm2    # A[i+1] .. A[i+8]

    vaddpd %ymm1, %ymm0, %ymm0          # A[i-1]+A[i]
    vaddpd %ymm2, %ymm0, %ymm0          # + A[i+1]
    vmulpd %ymm15, %ymm0, %ymm0         # /3

    # Store to B[i..i+7]
    vmovupd %ymm0, (%rcx, %r12, 8)

    add $8, %r12
    cmp %r9, %r12
    jle .L_B_vector_loop

    # Scalar remainder for B (if any)
.L_B_scalar_remainder:
    cmp %r8, %r12
    jg .L_B_done
.L_B_scalar:
    mov %r12, %r13
    mov (%rdx, %r13, 8), %xmm0         # A[i-1]
    mov 8(%rdx, %r13, 8), %xmm1        # A[i]
    mov 16(%rdx, %r13, 8), %xmm2       # A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rcx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_B_scalar
.L_B_done:

    # --- A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    xor %r11, %r11
    mov $1, %r12             # scalar index start
    cmp $8, %r8
    jl .L_A_scalar_only

.L_A_vector_loop:
    vmovupd (%rcx, %r12, 8), %ymm0      # B[i-1] .. B[i+6]
    vmovupd 8(%rcx, %r12, 8), %ymm1     # B[i] .. B[i+7]
    vmovupd 16(%rcx, %r12, 8), %ymm2    # B[i+1] .. B[i+8]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx, %r12, 8)

    add $8, %r12
    cmp %r9, %r12
    jle .L_A_vector_loop

.L_A_scalar_remainder:
    cmp %r8, %r12
    jg .L_A_done
.L_A_scalar:
    mov %r12, %r13
    mov (%rcx, %r13, 8), %xmm0         # B[i-1]
    mov 8(%rcx, %r13, 8), %xmm1        # B[i]
    mov 16(%rcx, %r13, 8), %xmm2       # B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rdx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_A_scalar
.L_A_done:

    inc %r10
    cmp %rdi, %r10
    jl .L_time_loop
    jmp .L_end

.L_scalar_only:
    # No vectorization, scalar loops for both steps
.L_time_scalar:
    mov $1, %r12
.L_B_scalar_all:
    mov %r12, %r13
    mov (%rdx, %r13, 8), %xmm0
    mov 8(%rdx, %r13, 8), %xmm1
    mov 16(%rdx, %r13, 8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rcx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_B_scalar_all

    mov $1, %r12
.L_A_scalar_all:
    mov %r12, %r13
    mov (%rcx, %r13, 8), %xmm0
    mov 8(%rcx, %r13, 8), %xmm1
    mov 16(%rcx, %r13, 8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rdx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_A_scalar_all

    inc %r10
    cmp %rdi, %r10
    jl .L_time_scalar

.L_end:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .rodata
    .align 8
.L_third:
    .double 0.33333333333333333333
