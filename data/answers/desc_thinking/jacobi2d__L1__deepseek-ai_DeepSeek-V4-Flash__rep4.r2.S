.text
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # interior_size = n - 2
    movq %r13, %rax
    subq $2, %rax

    # Loop over tsteps
.L_tsteps:
    # --- Phase 1: B = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movq $1, %r8             # i = 1
    .p2align 4
.L_outer1:
    cmpq %rax, %r8
    jg .L_end_outer1

    # Compute row offsets
    movq %r8, %rcx
    imulq %r13, %rcx        # i*n
    leaq (%r14,%rcx,8), %r9   # &A[i][0]
    leaq (%r15,%rcx,8), %r10  # &B[i][0]

    # Row i-1
    movq %r8, %r11
    decq %r11
    imulq %r13, %r11
    leaq (%r14,%r11,8), %r11  # &A[i-1][0]

    # Row i+1
    movq %r8, %rdx
    incq %rdx
    imulq %r13, %rdx
    leaq (%r14,%rdx,8), %rdx  # &A[i+1][0]

    # Process row: j from 1 to n-2
    movq $1, %rbx            # j = 1
    .p2align 4
.L_inner1:
    cmpq %rax, %rbx
    jg .L_end_inner1

    # Load A[i][j], A[i][j-1], A[i][j+1]
    movsd (%r9,%rbx,8), %xmm0   # A[i][j]
    movsd (%r9,%rbx,8), %xmm1   # Will compute stencil
    
    # A[i][j-1]
    movq %rbx, %rcx
    decq %rcx
    movsd (%r9,%rcx,8), %xmm2   # A[i][j-1]
    addsd %xmm2, %xmm0
    
    # A[i][j+1]
    movq %rbx, %rcx
    incq %rcx
    movsd (%r9,%rcx,8), %xmm2   # A[i][j+1]
    addsd %xmm2, %xmm0
    
    # A[i-1][j]
    movsd (%r11,%rbx,8), %xmm2  # A[i-1][j]
    addsd %xmm2, %xmm0
    
    # A[i+1][j]
    movsd (%rdx,%rbx,8), %xmm2  # A[i+1][j]
    addsd %xmm2, %xmm0
    
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%r10,%rbx,8)  # B[i][j]

    incq %rbx
    jmp .L_inner1
.L_end_inner1:

    incq %r8
    jmp .L_outer1
.L_end_outer1:

    # --- Phase 2: A = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    movq $1, %r8
    .p2align 4
.L_outer2:
    cmpq %rax, %r8
    jg .L_end_outer2

    # Compute row offsets
    movq %r8, %rcx
    imulq %r13, %rcx        # i*n
    leaq (%r15,%rcx,8), %r10  # &B[i][0]
    leaq (%r14,%rcx,8), %r9   # &A[i][0]

    # Row i-1
    movq %r8, %r11
    decq %r11
    imulq %r13, %r11
    leaq (%r15,%r11,8), %r11  # &B[i-1][0]

    # Row i+1
    movq %r8, %rdx
    incq %rdx
    imulq %r13, %rdx
    leaq (%r15,%rdx,8), %rdx  # &B[i+1][0]

    # Process row: j from 1 to n-2
    movq $1, %rbx            # j = 1
    .p2align 4
.L_inner2:
    cmpq %rax, %rbx
    jg .L_end_inner2

    # Load B[i][j]
    movsd (%r10,%rbx,8), %xmm0   # B[i][j]
    
    # B[i][j-1]
    movq %rbx, %rcx
    decq %rcx
    movsd (%r10,%rcx,8), %xmm1   # B[i][j-1]
    addsd %xmm1, %xmm0
    
    # B[i][j+1]
    movq %rbx, %rcx
    incq %rcx
    movsd (%r10,%rcx,8), %xmm1   # B[i][j+1]
    addsd %xmm1, %xmm0
    
    # B[i-1][j]
    movsd (%r11,%rbx,8), %xmm1   # B[i-1][j]
    addsd %xmm1, %xmm0
    
    # B[i+1][j]
    movsd (%rdx,%rbx,8), %xmm1   # B[i+1][j]
    addsd %xmm1, %xmm0
    
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%r9,%rbx,8)    # A[i][j]

    incq %rbx
    jmp .L_inner2
.L_end_inner2:

    incq %r8
    jmp .L_outer2
.L_end_outer2:

    decq %r12
    jnz .L_tsteps

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.Lend:
.size jacobi2d, .Lend - jacobi2d

.section .rodata
.LC0:
    .double 0.2
