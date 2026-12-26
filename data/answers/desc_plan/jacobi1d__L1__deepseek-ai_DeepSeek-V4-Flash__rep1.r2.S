.globl jacobi1d
.text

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

    # Outer loop over tsteps
.Louter_loop:
    cmpq $0, %r12
    jle .Lend

    # ---- B update (vector loop) ----
    xorq %r8, %r8            # vector index j = 0
    testq %r10, %r10
    jz .LB_scalar_loop

.LB_vec_loop:
    cmpq %r10, %r8
    jge .LB_scalar_loop

    # Compute pointer offsets for this vector iteration
    movq %r8, %r9
    shlq $5, %r9            # r9 = j*32 (bytes offset for 4 doubles)
    
    # Left pointer: A + j*32
    movq %r13, %rcx
    addq %r9, %rcx          # rcx = A + j*32 (left)
    
    # Load three overlapping vectors
    vmovupd (%rcx), %ymm0      # A[i-1..i+2] for i=1+j*4
    vmovupd 8(%rcx), %ymm1     # A[i..i+3]
    vmovupd 16(%rcx), %ymm2    # A[i+1..i+4]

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
    addq $1, %rax            # +1 (start_index)
    movq %r15, %rcx          # remainder count
    testq %rcx, %rcx
    jz .LA_update_start

.LB_scalar_body:
    # Compute B[i] = (A[i-1]+A[i]+A[i+1])/3
    # Use rdx = i, with A and B bases in r13, r14
    movq %rax, %rdx          # rdx = i
    
    # Load A[i-1]
    leaq -1(%rdx), %r8
    movsd (%r13,%r8,8), %xmm0   # A[i-1]
    
    # Load A[i]
    movsd (%r13,%rdx,8), %xmm1  # A[i]
    
    # Load A[i+1]
    leaq 1(%rdx), %r8
    movsd (%r13,%r8,8), %xmm2   # A[i+1]
    
    # Compute sum
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1
    
    # Store to B[i]
    movsd %xmm1, (%r14,%rdx,8)  # B[i]

    incq %rax
    decq %rcx
    jnz .LB_scalar_body

.LA_update_start:
    # ---- A update (vector loop) ----
    xorq %r8, %r8            # vector index j = 0
    testq %r10, %r10
    jz .LA_scalar_loop

.LA_vec_loop:
    cmpq %r10, %r8
    jge .LA_scalar_loop

    # Compute pointer offsets for this vector iteration
    movq %r8, %r9
    shlq $5, %r9            # r9 = j*32
    
    # Left pointer: B + j*32
    movq %r14, %rcx
    addq %r9, %rcx          # rcx = B + j*32 (left)
    
    # Load three overlapping vectors
    vmovupd (%rcx), %ymm0      # B[i-1..i+2]
    vmovupd 8(%rcx), %ymm1     # B[i..i+3]
    vmovupd 16(%rcx), %ymm2    # B[i+1..i+4]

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
    movq %rax, %rdx          # rdx = i
    
    # Load B[i-1]
    leaq -1(%rdx), %r8
    movsd (%r14,%r8,8), %xmm0   # B[i-1]
    
    # Load B[i]
    movsd (%r14,%rdx,8), %xmm1  # B[i]
    
    # Load B[i+1]
    leaq 1(%rdx), %r8
    movsd (%r14,%r8,8), %xmm2   # B[i+1]
    
    # Compute sum
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    mulsd %xmm15, %xmm1
    
    # Store to A[i]
    movsd %xmm1, (%r13,%rdx,8)  # A[i]

    incq %rax
    decq %rcx
    jnz .LA_scalar_body

.Louter_dec:
    decq %r12
    jmp .Louter_loop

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
