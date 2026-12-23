/* jacobi2d.S - x86-64 assembly implementation of Jacobi 2D stencil */
.globl jacobi2d

.section .rodata
.align 8
.LC0:
    .double 0.2

.text
assembler:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # System V calling convention:
    #   rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers (for the whole function)
    movq %rdi, %r12      # r12 = tsteps
    movq %rsi, %r13      # r13 = n
    movq %rdx, %r14      # r14 = A
    movq %rcx, %r15      # r15 = B

    # Load constant 0.2 into xmm5
    movsd .LC0(%rip), %xmm5

.Louter_loop:
    testq %r12, %r12
    jz  .Ldone           # if tsteps == 0, exit

    # ======================================================================
    # Phase 1: update B interior from A interior
    # for i = 1 .. n-2
    #   for j = 1 .. n-2
    #     B[i][j] = 0.2 * ( A[i][j-1] + A[i][j] + A[i][j+1]
    #                        + A[i-1][j] + A[i+1][j] )
    # ======================================================================
    movq $1, %rbx        # i = 1
.Lphase1_i_loop:
    # check i <= n-2
    movq %r13, %r10
    subq $2, %r10        # r10 = n-2
    cmpq %r10, %rbx
    jg  .Lphase1_i_done   # if i > n-2, exit

    # Compute row offsets:
    #   rax = i*n
    #   rcx = (i-1)*n
    #   rdx = (i+1)*n
    movq %rbx, %rax
    imulq %r13, %rax
    leaq -1(%rbx), %rcx
    imulq %r13, %rcx
    leaq 1(%rbx), %rdx
    imulq %r13, %rdx

    # Row start pointers (each element is 8 bytes)
    leaq (%r14,%rax,8), %r8    # r8 = &A[i][0]
    leaq (%r14,%rcx,8), %r9    # r9 = &A[i-1][0]
    leaq (%r14,%rdx,8), %r10   # r10 = &A[i+1][0]
    leaq (%r15,%rax,8), %r11   # r11 = &B[i][0]

    # j = 1
    movq $1, %rcx
    movq %r13, %rdx
    subq $2, %rdx          # rdx = n-2

.Lphase1_j_loop:
    cmpq %rdx, %rcx
    jg  .Lphase1_j_done    # if j > n-2, exit

    # Load neighbors into xmm0
    # A[i][j-1]
    leaq -1(%rcx), %rax
    movsd (%r8,%rax,8), %xmm0
    # A[i][j]
    movsd (%r8,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    # A[i][j+1]
    leaq 1(%rcx), %rax
    movsd (%r8,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    # A[i-1][j]
    movsd (%r9,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    # A[i+1][j]
    movsd (%r10,%rcx,8), %xmm1
    addsd %xmm1, %xmm0

    # Multiply by 0.2
    mulsd %xmm5, %xmm0

    # Store to B[i][j]
    movsd %xmm0, (%r11,%rcx,8)

    incq %rcx              # j++
    jmp .Lphase1_j_loop
.Lphase1_j_done:

    incq %rbx              # i++
    jmp .Lphase1_i_loop
.Lphase1_i_done:

    # ======================================================================
    # Phase 2: update A interior from B interior
    # for i = 1 .. n-2
    #   for j = 1 .. n-2
    #     A[i][j] = 0.2 * ( B[i][j-1] + B[i][j] + B[i][j+1]
    #                        + B[i-1][j] + B[i+1][j] )
    # ======================================================================
    movq $1, %rbx          # i = 1
.Lphase2_i_loop:
    movq %r13, %r10
    subq $2, %r10          # r10 = n-2
    cmpq %r10, %rbx
    jg  .Lphase2_i_done

    # Compute row offsets
    movq %rbx, %rax
    imulq %r13, %rax
    leaq -1(%rbx), %rcx
    imulq %r13, %rcx
    leaq 1(%rbx), %rdx
    imulq %r13, %rdx

    # Row start pointers for B (source) and A (destination)
    leaq (%r15,%rax,8), %r8    # r8 = &B[i][0]
    leaq (%r15,%rcx,8), %r9    # r9 = &B[i-1][0]
    leaq (%r15,%rdx,8), %r10   # r10 = &B[i+1][0]
    leaq (%r14,%rax,8), %r11   # r11 = &A[i][0]

    movq $1, %rcx          # j = 1
    movq %r13, %rdx
    subq $2, %rdx          # rdx = n-2

.Lphase2_j_loop:
    cmpq %rdx, %rcx
    jg  .Lphase2_j_done

    # Load neighbors from B into xmm0
    leaq -1(%rcx), %rax
    movsd (%r8,%rax,8), %xmm0   # B[i][j-1]
    movsd (%r8,%rcx,8), %xmm1   # B[i][j]
    addsd %xmm1, %xmm0
    leaq 1(%rcx), %rax
    movsd (%r8,%rax,8), %xmm1   # B[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%r9,%rcx,8), %xmm1   # B[i-1][j]
    addsd %xmm1, %xmm0
    movsd (%r10,%rcx,8), %xmm1  # B[i+1][j]
    addsd %xmm1, %xmm0

    # Multiply by 0.2
    mulsd %xmm5, %xmm0

    # Store to A[i][j]
    movsd %xmm0, (%r11,%rcx,8)

    incq %rcx
    jmp .Lphase2_j_loop
.Lphase2_j_done:

    incq %rbx
    jmp .Lphase2_i_loop
.Lphase2_i_done:

    # End of one time step
    decq %r12              # tsteps--
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
