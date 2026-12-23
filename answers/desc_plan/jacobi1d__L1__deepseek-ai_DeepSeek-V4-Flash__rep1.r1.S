.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# Arguments:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved for stability
    movq %rdi, %r12          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r13          # A base
    movq %rcx, %r14          # B base

    # Early exit if n < 3 (no interior points)
    cmpq $3, %rbx
    jl .Lend

    # Constant 1/3 in ymm15
    movsd .Lone_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Number of interior elements = n - 2
    leaq -2(%rbx), %rax      # %rax = n-2
    movq %rax, %r15          # save total interior count

    # Vector width = 4 doubles
    movq %rax, %r11
    shrq $2, %r11            # full vector iterations = (n-2)/4
    movq %r11, %r10          # save for later
    shlq $2, %r11            # *4 = elements covered by vectors
    subq %r11, %r15          # remainder = (n-2) % 4

    # If full vector iterations == 0, skip to scalar only
    testq %r10, %r10
    jz .Louter_start

    # Outer loop over tsteps
.Louter_start:
    cmpq $0, %r12
    jle .Lend

    # ---- B update (vector loop) ----
    xorq %r8, %r8            # vector index j = 0
    # For vector j, base element index i0 = 1 + j*4
    # Compute pointers:
    # left  = A + (i0-1)*8 = A + (0 + j*4)*8 = A + j*32
    # center= A + i0*8     = A + (1 + j*4)*8 = A + 8 + j*32
    # right = A + (i0+1)*8 = A + (2 + j*4)*8 = A + 16 + j*32
.LB_vec_loop:
    cmpq %r10, %r8
    jge .LB_scalar_loop

    # Compute left pointer = A + j*32 = A + (j*4)*8
    # Use imul for j*32
    movq %r8, %r9
    shlq $5, %r9            # r9 = j*32
    movq %r13, %rcx
    addq %r9, %rcx          # rcx = A + j*32 (left)
    leaq 8(%rcx), %rdx      # center = left + 8
    leaq 16(%rcx), %rsi     # right = left + 16

    vmovupd (%rcx), %ymm0      # A[i-1..i+2] for i=1+j*4
    vmovupd (%rdx), %ymm1      # A[i..i+3]
    vmovupd (%rsi), %ymm2      # A[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm3 # A[i-1]+A[i]
    vaddpd %ymm2, %ymm3, %ymm3 # +A[i+1]
    vmulpd %ymm15, %ymm3, %ymm3 # /3

    # Store to B[i..i+3] = B + (1 + j*4)*8 = B + 8 + j*32
    movq %r14, %rcx
    addq %r9, %rcx          # rcx = B + j*32
    addq $8, %rcx           # rcx = B + 8 + j*32
    vmovupd %ymm3, (%rcx)

    incq %r8
    jmp .LB_vec_loop

.LB_scalar_loop:
    # Scalar remainder for B update
    # Start index = 1 + full_vec*4
    movq %r10, %rax
    shlq $2, %rax            # full_vec*4
    addq $1, %rax            # +1
    movq %r15, %rcx          # remainder count
    testq %rcx, %rcx
    jz .LA_vec_start

.LB_scalar_body:
    # Compute B[i] = (A[i-1]+A[i]+A[i+1])/3
    leaq -1(%rax), %r8       # i-1
    movq %r13, %rdx
    movsd (%rdx,%r8,8), %xmm0   # A[i-1]
    movq %r13, %rdx
    movsd (%rdx,%rax,8), %xmm1  # A[i]
    movq %r13, %rdx
    addq $1, %r8
    movsd (%rdx,%r8,8), %xmm2   # A[i+1]  (note r8 now = i)
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1
    movq %r14, %rdx
    movsd %xmm1, (%rdx,%rax,8)  # B[i]

    incq %rax
    decq %rcx
    jnz .LB_scalar_body

.LA_vec_start:
    # ---- A update (vector loop) ----
    xorq %r8, %r8            # vector index j = 0
    # B base = %r14, A base = %r13
.LA_vec_loop:
    cmpq %r10, %r8
    jge .LA_scalar_loop

    # Compute left pointer = B + j*32
    movq %r8, %r9
    shlq $5, %r9            # r9 = j*32
    movq %r14, %rcx
    addq %r9, %rcx          # rcx = B + j*32 (left)
    leaq 8(%rcx), %rdx      # center = left + 8
    leaq 16(%rcx), %rsi     # right = left + 16

    vmovupd (%rcx), %ymm0      # B[i-1..i+2]
    vmovupd (%rdx), %ymm1      # B[i..i+3]
    vmovupd (%rsi), %ymm2      # B[i+1..i+4]

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm15, %ymm3, %ymm3

    # Store to A[i..i+3] = A + (1 + j*4)*8 = A + 8 + j*32
    movq %r13, %rcx
    addq %r9, %rcx          # rcx = A + j*32
    addq $8, %rcx           # rcx = A + 8 + j*32
    vmovupd %ymm3, (%rcx)

    incq %r8
    jmp .LA_vec_loop

.LA_scalar_loop:
    # Scalar remainder for A update
    movq %r10, %rax
    shlq $2, %rax
    addq $1, %rax            # start index = 1 + full_vec*4
    movq %r15, %rcx
    testq %rcx, %rcx
    jz .Louter_dec

.LA_scalar_body:
    # Compute A[i] = (B[i-1]+B[i]+B[i+1])/3
    leaq -1(%rax), %r8
    movq %r14, %rdx
    movsd (%rdx,%r8,8), %xmm0   # B[i-1]
    movq %r14, %rdx
    movsd (%rdx,%rax,8), %xmm1  # B[i]
    movq %r14, %rdx
    addq $1, %r8
    movsd (%rdx,%r8,8), %xmm2   # B[i+1]
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1
    movq %r13, %rdx
    movsd %xmm1, (%rdx,%rax,8)  # A[i]

    incq %rax
    decq %rcx
    jnz .LA_scalar_body

.Louter_dec:
    decq %r12
    jmp .Louter_start

.Lend:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333
