.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    # Compute stride = n * 8
    movq    %rsi, %r11
    salq    $3, %r11                # R11 = stride_bytes

    # n_interior = n - 2
    movq    %rsi, %r8
    subq    $2, %r8                 # R8 = n_interior (row loop bound)

    # vec_count = n_interior / 4
    movq    %r8, %r9
    shrq    $2, %r9                 # R9 = vec_count

    # rem_count = n_interior % 4
    movq    %r8, %r10
    andq    $3, %r10                # R10 = rem_count

    # Broadcast 0.2 to YMM15
    vbroadcastsd const_0_2(%rip), %ymm15

    # Outer loop over tsteps
.L_outer:
    # ---------------------------------------------------------
    # Phase 1: compute B from A
    # ---------------------------------------------------------
    # Initialize row pointers for i = 1
    movq    %rdx, %r13              # R13 = A[0]
    leaq    (%rdx,%r11), %r14       # R14 = A[1]
    leaq    (%rdx,%r11,2), %r15     # R15 = A[2]
    leaq    (%rcx,%r11), %rbx       # RBX = B[1]
    movq    $1, %r12                # R12 = row index i

.L_row_loop_phase1:
    # Initialize column byte offset for j=1 (8 bytes)
    movq    $8, %rax
    # Vector loop over interior columns (4 at a time)
    testq   %r9, %r9
    jz      .L_scalar_phase1
    movq    %r9, %rsi               # RSI = vector loop counter
.L_vec_loop_phase1:
    # Load center row: left, center, right (overlapping)
    vmovupd -8(%r14,%rax), %ymm0    # L = A[i][j-1 .. j+2]
    vmovupd (%r14,%rax), %ymm1      # C = A[i][j   .. j+3]
    vmovupd 8(%r14,%rax), %ymm2     # R = A[i][j+1 .. j+4]
    # Load up and down rows
    vmovupd (%r13,%rax), %ymm3      # U = A[i-1][j .. j+3]
    vmovupd (%r15,%rax), %ymm4      # D = A[i+1][j .. j+3]

    # Sum = C + L + R + U + D
    vaddpd  %ymm0, %ymm1, %ymm5     # C + L
    vaddpd  %ymm2, %ymm5, %ymm5     # + R
    vaddpd  %ymm3, %ymm5, %ymm5     # + U
    vaddpd  %ymm4, %ymm5, %ymm5     # + D
    # Multiply by 0.2
    vmulpd  %ymm15, %ymm5, %ymm5
    # Store to B[i]
    vmovupd %ymm5, (%rbx,%rax)

    addq    $32, %rax               # advance 4 columns (32 bytes)
    decq    %rsi
    jnz     .L_vec_loop_phase1

    # Scalar remainder loop
.L_scalar_phase1:
    testq   %r10, %r10
    jz      .L_row_inc_phase1
    movq    %r10, %rsi              # RSI = scalar loop counter
.L_scalar_loop_phase1:
    vmovsd  (%r14,%rax), %xmm0              # center
    vaddsd  -8(%r14,%rax), %xmm0, %xmm0     # left
    vaddsd  8(%r14,%rax), %xmm0, %xmm0      # right
    vaddsd  (%r13,%rax), %xmm0, %xmm0       # up
    vaddsd  (%r15,%rax), %xmm0, %xmm0       # down
    vmulsd  const_0_2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax)
    addq    $8, %rax
    decq    %rsi
    jnz     .L_scalar_loop_phase1

    # Advance to next row
.L_row_inc_phase1:
    movq    %r14, %r13              # A[i-1] <- A[i]
    movq    %r15, %r14              # A[i]   <- A[i+1]
    addq    %r11, %r15              # A[i+1] += stride
    addq    %r11, %rbx              # B[i]   += stride
    incq    %r12
    cmpq    %r8, %r12
    jle     .L_row_loop_phase1

    # ---------------------------------------------------------
    # Phase 2: compute A from B
    # ---------------------------------------------------------
    # Initialize row pointers for i = 1
    movq    %rcx, %rbp              # RBP = B[0]
    leaq    (%rcx,%r11), %rbx       # RBX = B[1]
    leaq    (%rcx,%r11,2), %rsi     # RSI = B[2]
    leaq    (%rdx,%r11), %r14       # R14 = A[1] (destination)
    movq    $1, %r12                # R12 = row index i

.L_row_loop_phase2:
    # Initialize column byte offset for j=1
    movq    $8, %rax
    testq   %r9, %r9
    jz      .L_scalar_phase2
    movq    %r9, %r13               # R13 = vector loop counter
.L_vec_loop_phase2:
    vmovupd -8(%rbx,%rax), %ymm0    # L = B[i][j-1 .. j+2]
    vmovupd (%rbx,%rax), %ymm1      # C = B[i][j   .. j+3]
    vmovupd 8(%rbx,%rax), %ymm2     # R = B[i][j+1 .. j+4]
    vmovupd (%rbp,%rax), %ymm3      # U = B[i-1][j .. j+3]
    vmovupd (%rsi,%rax), %ymm4      # D = B[i+1][j .. j+3]

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax)      # store to A[i]

    addq    $32, %rax
    decq    %r13
    jnz     .L_vec_loop_phase2

.L_scalar_phase2:
    testq   %r10, %r10
    jz      .L_row_inc_phase2
    movq    %r10, %r13              # R13 = scalar loop counter
.L_scalar_loop_phase2:
    vmovsd  (%rbx,%rax), %xmm0
    vaddsd  -8(%rbx,%rax), %xmm0, %xmm0
    vaddsd  8(%rbx,%rax), %xmm0, %xmm0
    vaddsd  (%rbp,%rax), %xmm0, %xmm0
    vaddsd  (%rsi,%rax), %xmm0, %xmm0
    vmulsd  const_0_2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax)
    addq    $8, %rax
    decq    %r13
    jnz     .L_scalar_loop_phase2

.L_row_inc_phase2:
    movq    %rbx, %rbp              # B[i-1] <- B[i]
    movq    %rsi, %rbx              # B[i]   <- B[i+1]
    addq    %r11, %rsi              # B[i+1] += stride
    addq    %r11, %r14              # A[i]   += stride
    incq    %r12
    cmpq    %r8, %r12
    jle     .L_row_loop_phase2

    # Decrement tsteps and repeat
    decq    %rdi
    jnz     .L_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
