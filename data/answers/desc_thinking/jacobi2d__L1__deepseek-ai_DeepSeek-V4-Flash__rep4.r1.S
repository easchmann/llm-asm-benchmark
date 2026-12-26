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
1:
    # --- Phase 1: B = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movq $1, %r8             # i = 1
    .p2align 4
.L_outer1:
    cmpq %rax, %r8
    jg .L_end_outer1

    # row i base pointers
    movq %r8, %rcx
    imulq %r13, %rcx
    leaq (%r14,%rcx,8), %r9   # &A[i][0]
    leaq (%r15,%rcx,8), %r10  # &B[i][0]

    # row i-1
    movq %r8, %r11
    decq %r11
    imulq %r13, %r11
    leaq (%r14,%r11,8), %r11  # &A[i-1][0]

    # row i+1
    movq %r8, %rdx
    incq %rdx
    imulq %r13, %rdx
    leaq (%r14,%rdx,8), %rdx  # &A[i+1][0]

    movq $1, %r9             # j = 1
    .p2align 4
.L_inner1:
    cmpq %rax, %r9
    jg .L_end_inner1

    # Load A[i][j], A[i][j-1], A[i][j+1]
    movsd (%r9,%r10,8), %xmm0   # A[i][j]
    movq %r9, %rcx
    decq %rcx
    movsd (%r10,%rcx,8), %xmm1   # A[i][j-1]
    movq %r9, %rcx
    incq %rcx
    movsd (%r10,%rcx,8), %xmm2   # A[i][j+1]

    # A[i-1][j] and A[i+1][j]
    movsd (%r11,%r9,8), %xmm3
    movsd (%rdx,%r9,8), %xmm4

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%r15,%r9,8)   # B[i][j]

    incq %r9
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

    movq %r8, %rcx
    imulq %r13, %rcx
    leaq (%r15,%rcx,8), %r10  # &B[i][0]
    leaq (%r14,%rcx,8), %r9   # &A[i][0]

    movq %r8, %r11
    decq %r11
    imulq %r13, %r11
    leaq (%r15,%r11,8), %r11  # &B[i-1][0]

    movq %r8, %rdx
    incq %rdx
    imulq %r13, %rdx
    leaq (%r15,%rdx,8), %rdx  # &B[i+1][0]

    movq $1, %r9
    .p2align 4
.L_inner2:
    cmpq %rax, %r9
    jg .L_end_inner2

    movsd (%r10,%r9,8), %xmm0   # B[i][j]
    movq %r9, %rcx
    decq %rcx
    movsd (%r10,%rcx,8), %xmm1   # B[i][j-1]
    movq %r9, %rcx
    incq %rcx
    movsd (%r10,%rcx,8), %xmm2   # B[i][j+1]

    movsd (%r11,%r9,8), %xmm3   # B[i-1][j]
    movsd (%rdx,%r9,8), %xmm4   # B[i+1][j]

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0
    mulsd .LC0(%rip), %xmm0
    movsd %xmm0, (%r14,%r9,8)   # A[i][j]

    incq %r9
    jmp .L_inner2
.L_end_inner2:

    incq %r8
    jmp .L_outer2
.L_end_outer2:

    decq %r12
    jnz 1b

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
