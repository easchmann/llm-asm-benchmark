# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.text
.globl jacobi2d
.type jacobi2d, @function

# Constant 0.2
.section .rodata
.align 8
.Lconst_0p2:
    .quad 1077862552116608000  # 0.2

.text

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9

    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    cmpq    $1, %r12
    jl      .Ldone
    cmpq    $3, %r13
    jl      .Ldone

    # Precompute n*8 for vertical stride in bytes
    movq    %r13, %r8
    salq    $3, %r8           # r8 = n*8 (bytes)

.Lstep_loop:
    # --- Compute B interior from A ---
    # Loop i from 1 to n-2 (inclusive)
    movq    $1, %rcx
.Lb_i_loop:
    cmpq    %r13, %rcx
    jge     .Lb_done

    # Pointer to A[i][1] (start of row i, column 1)
    # offset = i * n * 8 + 1 * 8 = (i*n + 1) * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    1(%rax), %rax     # rax = i*n + 1
    leaq    (, %rax, 8), %rax # rax = (i*n+1)*8
    addq    %r14, %rax        # rax = &A[i][1]

    # Loop j from 1 to n-2 (inclusive)
    movq    $1, %rdx
.Lb_j_loop:
    cmpq    %r13, %rdx
    jge     .Lb_next_i

    # rax points to A[i][j]
    # Load 5 values from A
    movsd   (%rax), %xmm1          # A[i][j]
    movsd   -8(%rax), %xmm2        # A[i][j-1]
    movsd   8(%rax), %xmm3         # A[i][j+1]
    movsd   (%rax, %r8), %xmm4     # A[i+1][j]
    movq    %r8, %r9
    negq    %r9
    movsd   (%rax, %r9), %xmm5     # A[i-1][j]

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    movsd   .Lconst_0p2(%rip), %xmm6
    mulsd   %xmm6, %xmm1

    # Store to B[i][j]
    # B pointer = %r15
    # Compute &B[i][j]
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (, %r10, 8), %r10
    addq    %r15, %r10
    movsd   %xmm1, (%r10)

    # Advance j pointer by 8 bytes and increment j index
    addq    $8, %rax        # rax points to A[i][j+1] for next iteration
    incq    %rdx
    jmp     .Lb_j_loop
.Lb_next_i:
    incq    %rcx
    jmp     .Lb_i_loop
.Lb_done:

    # --- Compute A interior from B ---
    # Loop i from 1 to n-2 (inclusive)
    movq    $1, %rcx
.La_i_loop:
    cmpq    %r13, %rcx
    jge     .Lnext_step

    # Pointer to B[i][1]
    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    1(%rax), %rax     # rax = i*n + 1
    leaq    (, %rax, 8), %rax # rax = (i*n+1)*8
    addq    %r15, %rax        # rax = &B[i][1]

    # Loop j from 1 to n-2 (inclusive)
    movq    $1, %rdx
.La_j_loop:
    cmpq    %r13, %rdx
    jge     .La_next_i

    # rax points to B[i][j]
    movsd   (%rax), %xmm1          # B[i][j]
    movsd   -8(%rax), %xmm2        # B[i][j-1]
    movsd   8(%rax), %xmm3         # B[i][j+1]
    movsd   (%rax, %r8), %xmm4     # B[i+1][j]
    movq    %r8, %r9
    negq    %r9
    movsd   (%rax, %r9), %xmm5     # B[i-1][j]

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    movsd   .Lconst_0p2(%rip), %xmm6
    mulsd   %xmm6, %xmm1

    # Store to A[i][j]
    movq    %rcx, %r10
    imulq   %r13, %r10
    addq    %rdx, %r10
    leaq    (, %r10, 8), %r10
    addq    %r14, %r10
    movsd   %xmm1, (%r10)

    # Advance
    addq    $8, %rax        # rax points to B[i][j+1] for next iteration
    incq    %rdx
    jmp     .La_j_loop
.La_next_i:
    incq    %rcx
    jmp     .La_i_loop
.Lnext_step:
    decq    %r12
    cmpq    $0, %r12
    jg      .Lstep_loop

.Ldone:
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
