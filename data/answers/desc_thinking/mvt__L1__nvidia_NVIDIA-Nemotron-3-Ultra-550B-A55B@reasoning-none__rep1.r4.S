.section .text
.align 16
.globl mvt
.type mvt, @function
mvt:
    # RDI = n
    # RSI = x1
    # RDX = x2
    # RCX = y_1
    # R8  = y_2
    # R9  = A (row-major, n x n)

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp       # n
    movq %rsi, %r12       # x1
    movq %rdx, %r13       # x2
    movq %rcx, %r14       # y_1
    movq %r8,  %r15       # y_2
    # r9 = A

    # ---------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]  (row-wise)
    # ---------------------------------------------------------
    testq %rbp, %rbp
    jle   part1_done      # n <= 0 (should not happen per spec)

    xorq %rax, %rax       # row index i = 0

row_loop:
    # address of row i: A + i * n * 8
    movq %rax, %rdx
    imulq %rbp, %rdx      # i * n
    leaq (%r9,%rdx,8), %rsi   # &A[i*n]
    vmovsd (%r12,%rax,8), %xmm0   # load x1[i]

    xorq %rcx, %rcx       # column index j = 0
    vxorpd %ymm1, %ymm1, %ymm1  # accumulator for 4 doubles

    leaq -3(%rbp), %rdx   # n-4
    cmpq %rcx, %rdx
    jl    row_scalar_loop

row_vec_loop:
    # load 4 elements from A row
    vmovupd (%rsi,%rcx,8), %ymm2
    # load 4 elements from y_1
    vmovupd (%r14,%rcx,8), %ymm3
    # multiply
    vmulpd %ymm3, %ymm2, %ymm2
    # accumulate
    vaddpd %ymm2, %ymm1, %ymm1

    addq $4, %rcx
    cmpq %rcx, %rdx
    jge   row_vec_loop

row_scalar_loop:
    cmpq %rbp, %rcx
    jge   row_scalar_done

    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd (%r14,%rcx,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp   row_scalar_loop

row_scalar_done:
    # horizontal sum of %ymm1 into scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%r12,%rax,8)   # store x1[i]

    incq %rax
    cmpq %rbp, %rax
    jl    row_loop

part1_done:
    # ---------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]  (column-wise)
    # ---------------------------------------------------------
    testq %rbp, %rbp
    jle   all_done

    xorq %rax, %rax       # column index i = 0

col_loop:
    vmovsd (%r13,%rax,8), %xmm0   # load x2[i]

    xorq %rcx, %rcx       # row index j = 0
    vxorpd %ymm1, %ymm1, %ymm1  # accumulator for 4 doubles

    leaq -3(%rbp), %rdx   # n-4
    cmpq %rcx, %rdx
    jl    col_scalar_loop

col_vec_loop:
    # Load 4 elements of y_2
    vmovupd (%r15,%rcx,8), %ymm2
    # Load 4 elements from column i of A (rows j, j+1, j+2, j+3)
    # A[j*n + i], A[(j+1)*n + i], A[(j+2)*n + i], A[(j+3)*n + i]
    movq %rcx, %rdi
    imulq %rbp, %rdi      # j * n
    addq %rax, %rdi       # j*n + i
    vmovsd (%r9,%rdi,8), %xmm3           # A[j*n + i]
    
    leaq 1(%rcx), %rdi
    imulq %rbp, %rdi      # (j+1) * n
    addq %rax, %rdi       # (j+1)*n + i
    vmovsd (%r9,%rdi,8), %xmm4           # A[(j+1)*n + i]
    
    leaq 2(%rcx), %rdi
    imulq %rbp, %rdi      # (j+2) * n
    addq %rax, %rdi       # (j+2)*n + i
    vmovsd (%r9,%rdi,8), %xmm5           # A[(j+2)*n + i]
    
    leaq 3(%rcx), %rdi
    imulq %rbp, %rdi      # (j+3) * n
    addq %rax, %rdi       # (j+3)*n + i
    vmovsd (%r9,%rdi,8), %xmm6           # A[(j+3)*n + i]

    # Interleave the 4 scalars into a YMM register
    # Combine pairs into XMM registers using vunpcklpd
    vunpcklpd %xmm4, %xmm3, %xmm3        # xmm3 = {A[j*n+i], A[(j+1)*n+i]}
    vunpcklpd %xmm6, %xmm5, %xmm5        # xmm5 = {A[(j+2)*n+i], A[(j+3)*n+i]}
    # Combine into YMM
    vinsertf128 $1, %xmm5, %ymm3, %ymm3  # ymm3 = 4 elements of column i

    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $4, %rcx
    cmpq %rcx, %rdx
    jge   col_vec_loop

col_scalar_loop:
    cmpq %rbp, %rcx
    jge   col_scalar_done

    movq %rcx, %rdi
    imulq %rbp, %rdi      # j * n
    addq %rax, %rdi       # j*n + i
    vmovsd (%r9,%rdi,8), %xmm2        # A[j*n + i]
    vmulsd (%r15,%rcx,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp   col_scalar_loop

col_scalar_done:
    # horizontal sum of %ymm1 into scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%r13,%rax,8)   # store x2[i]

    incq %rax
    cmpq %rbp, %rax
    jl    col_loop

all_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
