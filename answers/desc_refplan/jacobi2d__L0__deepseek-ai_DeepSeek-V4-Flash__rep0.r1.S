    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    # Calculate 2 * tsteps for the half-step loop
    leaq (%rdi,%rdi), %rdi          # rdi = 2 * tsteps

    # Calculate stride = n * 8 bytes
    leaq (,%rsi,8), %rbx            # rbx = n * 8

    # Load 0.2 constant into ymm15
    vbroadcastsd .Lconst(%rip), %ymm15

    # Calculate vector loop upper bound: rax = 1 + ((n-2) & -4)
    leaq -2(%rsi), %rax             # rax = n - 2
    andq $-4, %rax                  # rax = (n-2) & -4
    addq $1, %rax                   # rax = 1 + ((n-2) & -4)

    .Louter:
    # Initialize row pointers for i = 1
    movq %rdx, %r10                 # r10 = source row i (A)
    addq %rbx, %r10                 # r10 = A + n*8 (row 1)
    
    movq %rcx, %r11                 # r11 = dest row i (B)
    addq %rbx, %r11                 # r11 = B + n*8 (row 1)
    
    movq %rdx, %r12                 # r12 = source row i-1 (row 0)
    movq %rdx, %r13                 # r13 = source row i+1
    addq %rbx, %r13                 # r13 = A + n*8 (row 1)
    addq %rbx, %r13                 # r13 = A + 2*n*8 (row 2)

    movq $1, %r8                    # r8 = row index i = 1

    .Lrow:
    cmpq %rsi, %r8                  # while i < n-1? (i < n-1 means i < n-1, we check i < n-1)
    jge .Lrow_end
    
    # Check if i < n-1 (for interior rows)
    leaq -1(%rsi), %r14             # r14 = n-1
    cmpq %r14, %r8
    jge .Lrow_end

    # Vector loop for columns
    movq $1, %r9                    # j = 1
    .Lvec:
    cmpq %rax, %r9                  # while j < rax
    jge .Lscalar

    # Load and compute for 4 columns at once
    vmovupd (%r10,%r9,8), %ymm0     # A[i][j + 0..3]
    vmovupd -8(%r10,%r9,8), %ymm1   # A[i][j-1 + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1    # A[i][j+1 + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13,%r9,8), %ymm1     # A[i+1][j + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1     # A[i-1][j + 0..3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)     # B[i][j + 0..3]

    addq $4, %r9
    jmp .Lvec

    .Lscalar:
    cmpq %rsi, %r9                  # while j < n-1 (actual n-1)
    addq $-1, %r14                  # r14 = n-2
    cmpq %r14, %r9
    jge .Lrow_next

    # Scalar computation for single element
    movsd (%r10,%r9,8), %xmm0       # A[i][j]
    addsd -8(%r10,%r9,8), %xmm0     # + A[i][j-1]
    addsd 8(%r10,%r9,8), %xmm0      # + A[i][j+1]
    addsd (%r13,%r9,8), %xmm0       # + A[i+1][j]
    addsd (%r12,%r9,8), %xmm0       # + A[i-1][j]
    mulsd %xmm15, %xmm0             # * 0.2
    movsd %xmm0, (%r11,%r9,8)       # B[i][j]

    incq %r9
    jmp .Lscalar

    .Lrow_next:
    # Advance all row pointers by one row
    addq %rbx, %r10                  # source row i -> i+1
    addq %rbx, %r11                  # dest row i -> i+1
    addq %rbx, %r12                  # source row i-1 -> i
    addq %rbx, %r13                  # source row i+1 -> i+2
    incq %r8                         # i++
    jmp .Lrow

    .Lrow_end:
    # Swap A and B for next half-step
    movq %rdx, %r14
    movq %rcx, %rdx
    movq %r14, %rcx

    decq %rdi
    jnz .Louter

    # Restore registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

    .section .rodata
    .Lconst:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
