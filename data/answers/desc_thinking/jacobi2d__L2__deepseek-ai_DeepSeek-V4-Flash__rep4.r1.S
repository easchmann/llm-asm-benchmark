    .text
    .globl jacobi2d
    .type jacobi2d, @function

/* 
   void jacobi2d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi2d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12         # tsteps
    movq %rsi, %r13         # n
    movq %rdx, %r14         # A
    movq %rcx, %r15         # B

    # For n < 3, no interior points; n >= 3 per spec, but handle small n safely
    cmpq $3, %r13
    jl .done

    # Compute interior column count = n-2
    movq %r13, %r10
    subq $2, %r10           # r10 = n-2 (number of interior columns)

    # Row stride in bytes = n * 8
    leaq (%r13,%r13,8), %r11   # r11 = 8*n

    # Constant 0.2
    movsd .Lvec5(%rip), %xmm4   # xmm4 = 0.2

    # Main loop over tsteps
.Lstep_loop:
    # --- Phase 1: compute B from A ---
    # Iterate over interior rows i = 1 to n-2
    movq $1, %rbx           # row index i

.Lb_rows:
    # Compute pointers for row i
    movq %rbx, %rax
    imulq %r13, %rax        # rax = i*n
    leaq (%r14,%rax,8), %r8  # r8 = &A[i][0]
    leaq (%r15,%rax,8), %r9  # r9 = &B[i][0]

    # Compute pointers for row i-1 and i+1
    movq %rax, %rdx
    subq %r13, %rdx         # (i-1)*n
    leaq (%r14,%rdx,8), %rsi # rsi = &A[i-1][0]
    addq %r13, %rax
    addq %r13, %rax         # (i+1)*n
    leaq (%r14,%rax,8), %rdi # rdi = &A[i+1][0]

    # Process interior columns j = 1 to n-2
    movq $1, %rcx           # column index j

.Lb_cols:
    # Load A[i][j]
    movsd (%r8,%rcx,8), %xmm0
    # A[i][j-1]
    movsd -8(%r8,%rcx,8), %xmm1
    # A[i][j+1]
    movsd 8(%r8,%rcx,8), %xmm2
    # A[i-1][j]
    movsd (%rsi,%rcx,8), %xmm3
    # A[i+1][j]
    movsd (%rdi,%rcx,8), %xmm5

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r9,%rcx,8)   # B[i][j]

    incq %rcx
    cmpq %r10, %rcx
    jle .Lb_cols

    incq %rbx
    cmpq %r10, %rbx
    jle .Lb_rows

    # --- Phase 2: compute A from B ---
    movq $1, %rbx           # row index i

.La_rows:
    movq %rbx, %rax
    imulq %r13, %rax        # rax = i*n
    leaq (%r15,%rax,8), %r8  # r8 = &B[i][0]
    leaq (%r14,%rax,8), %r9  # r9 = &A[i][0]

    movq %rax, %rdx
    subq %r13, %rdx
    leaq (%r15,%rdx,8), %rsi # rsi = &B[i-1][0]
    addq %r13, %rax
    addq %r13, %rax
    leaq (%r15,%rax,8), %rdi # rdi = &B[i+1][0]

    movq $1, %rcx           # column index j

.La_cols:
    movsd (%r8,%rcx,8), %xmm0
    movsd -8(%r8,%rcx,8), %xmm1
    movsd 8(%r8,%rcx,8), %xmm2
    movsd (%rsi,%rcx,8), %xmm3
    movsd (%rdi,%rcx,8), %xmm5

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r9,%rcx,8)   # A[i][j]

    incq %rcx
    cmpq %r10, %rcx
    jle .La_cols

    incq %rbx
    cmpq %r10, %rbx
    jle .La_rows

    decq %r12
    jnz .Lstep_loop

.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lvec5:
    .double 0.2
    .size jacobi2d, .-jacobi2d
