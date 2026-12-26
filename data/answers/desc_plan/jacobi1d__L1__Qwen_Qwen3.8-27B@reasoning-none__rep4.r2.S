    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A base
    movq    %rcx, %r15      # r15 = B base

    # Check if tsteps == 0
    cmpq    $0, %r12
    je      .Ldone

    # Compute count = n - 2
    # n >= 3, so count >= 1
    leaq    -2(%r13), %rax  # rax = n - 2

    # Check if count <= 0 (shouldn't happen, but just in case)
    cmpq    $0, %rax
    jle     .Ldone

    # Precompute 1/3.0 in a vector register
    # 1/3.0 = 0x3FD5555555555555
    # We'll load it once into ymm4 at the start of each outer iteration
    # Actually, let's load it once and keep it in ymm4 for the entire function.
    # But we need to make sure ymm4 is preserved across outer loop iterations.
    # Since we're using it in both passes, we can load it once before the outer loop.
    vmovapd .Lone_third, %ymm4  # Load 1/3.0 into ymm4

    # Outer loop: tsteps times
.Louter_loop:
    # Pass 1: A -> B
    # For i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0

    # Setup for vector loop
    # count = rax = n - 2
    # vec_count = count / 8
    # rem = count % 8

    movq    %rax, %rbx
    shrq    $3, %rbx        # rbx = vec_count
    andl    $7, %eax        # eax = rem

    # If vec_count > 0, do vector loop
    cmpq    $0, %rbx
    jle     .Lpass1_scalar

.Lpass1_vec:
    # Vector loop: process 8 elements at a time
    # i0 starts at 1
    # For each chunk:
    #   Load A[i0-1 .. i0+6] -> ymm0  (8 doubles from A + (i0-1)*8)
    #   Load A[i0   .. i0+7] -> ymm1  (8 doubles from A + i0*8)
    #   Load A[i0+1 .. i0+8] -> ymm2  (8 doubles from A + (i0+1)*8)
    #   ymm3 = ymm0 + ymm1 + ymm2
    #   ymm3 *= 1/3.0
    #   Store ymm3 to B + i0*8
    #   i0 += 8

    # i0 starts at 1, so base offset for A is (1-1)*8 = 0
    # Let's use a pointer approach
    # ptr_A_i_minus_1 = A + (i0-1)*8
    # ptr_A_i = A + i0*8
    # ptr_A_i_plus_1 = A + (i0+1)*8
    # ptr_B_i = B + i0*8

    # Initialize pointers
    leaq    (%r14), %rcx    # rcx = A + 0  (i0-1 = 0 when i0=1)
    leaq    8(%r14), %rdx   # rdx = A + 8  (i0 = 1)
    leaq    16(%r14), %r8   # r8 = A + 16  (i0+1 = 2)
    leaq    8(%r15), %r9    # r9 = B + 8   (i0 = 1)

.Lpass1_vec_loop:
    # Load three overlapping vectors from A
    vmovapd (%rcx), %ymm0   # A[i0-1 .. i0+6]
    vmovapd (%rdx), %ymm1   # A[i0 .. i0+7]
    vmovapd (%r8), %ymm2    # A[i0+1 .. i0+8]

    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    vaddpd  %ymm1, %ymm0, %ymm3  # ymm3 = ymm0 + ymm1
    vaddpd  %ymm2, %ymm3, %ymm3  # ymm3 = ymm3 + ymm2

    # Multiply by 1/3.0
    vmulpd  %ymm4, %ymm3, %ymm3

    # Store to B
    vmovapd %ymm3, (%r9)

    # Advance pointers by 64 bytes (8 doubles)
    addq    $64, %rcx
    addq    $64, %rdx
    addq    $64, %r8
    addq    $64, %r9

    # Decrement loop counter
    decq    %rbx
    jnz     .Lpass1_vec_loop

.Lpass1_scalar:
    # Scalar loop for remaining elements
    # i starts at 1 + 8*vec_count
    # rem elements to process
    testl   %eax, %eax
    je      .Lpass2_setup

    # i starts at 1 + 8*vec_count
    # vec_count = rbx (which is now 0 if we just finished vector loop, or was 0 initially)
    # Actually, rbx was decremented to 0. We need to compute the starting index.
    # Starting index i = 1 + 8 * (original vec_count)
    # original vec_count = (n-2) / 8
    # i = 1 + 8 * ((n-2) / 8)

    # Let's recompute:
    movq    %r13, %rax
    leaq    -2(%rax), %rax     # rax = n - 2
    shrq    $3, %rax           # rax = (n-2)/8
    salq    $3, %rax           # rax = 8 * ((n-2)/8)
    addq    $1, %rax           # rax = 1 + 8 * ((n-2)/8) = starting i

.Lpass1_scalar_loop:
    # Load A[i-1], A[i], A[i+1]
    # A base is r14
    # A[i-1] at r14 + (i-1)*8
    # A[i]   at r14 + i*8
    # A[i+1] at r14 + (i+1)*8

    movsd   -8(%r14,%rax,8), %xmm0  # A[i-1]
    movsd   (%r14,%rax,8), %xmm1    # A[i]
    movsd   8(%r14,%rax,8), %xmm2   # A[i+1]

    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third, %xmm0

    # Store to B[i]
    movsd   %xmm0, (%r15,%rax,8)

    # Next i
    incq    %rax
    decl    %eax
    jnz     .Lpass1_scalar_loop

.Lpass2_setup:
    # Pass 2: B -> A
    # For i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

    # Same structure as pass 1, but swap A and B roles
    # Count is the same: n - 2

    movq    %r13, %rax
    leaq    -2(%rax), %rax     # rax = n - 2
    movq    %rax, %rbx
    shrq    $3, %rbx           # rbx = vec_count
    andl    $7, %eax           # eax = rem

    # If vec_count > 0, do vector loop
    cmpq    $0, %rbx
    jle     .Lpass2_scalar

.Lpass2_vec:
    # Initialize pointers for B -> A
    # Now B is source, A is destination
    leaq    (%r15), %rcx       # rcx = B + 0
    leaq    8(%r15), %rdx      # rdx = B + 8
    leaq    16(%r15), %r8      # r8 = B + 16
    leaq    8(%r14), %r9       # r9 = A + 8

.Lpass2_vec_loop:
    vmovapd (%rcx), %ymm0
    vmovapd (%rdx), %ymm1
    vmovapd (%r8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3

    vmovapd %ymm3, (%r9)

    addq    $64, %rcx
    addq    $64, %rdx
    addq    $64, %r8
    addq    $64, %r9

    decq    %rbx
    jnz     .Lpass2_vec_loop

.Lpass2_scalar:
    testl   %eax, %eax
    je      .Ldecrement_outer

    movq    %r13, %rax
    leaq    -2(%rax), %rax
    shrq    $3, %rax
    salq    $3, %rax
    addq    $1, %rax

.Lpass2_scalar_loop:
    movsd   -8(%r15,%rax,8), %xmm0  # B[i-1]
    movsd   (%r15,%rax,8), %xmm1    # B[i]
    movsd   8(%r15,%rax,8), %xmm2   # B[i+1]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third, %xmm0

    movsd   %xmm0, (%r14,%rax,8)    # Store to A[i]

    incq    %rax
    decl    %eax
    jnz     .Lpass2_scalar_loop

.Ldecrement_outer:
    # Decrement outer loop counter
    decq    %r12
    jnz     .Louter_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .align 32
.Lone_third:
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555
    .quad   0x3FD5555555555555

    .section .note.GNU-stack,"",@progbits
