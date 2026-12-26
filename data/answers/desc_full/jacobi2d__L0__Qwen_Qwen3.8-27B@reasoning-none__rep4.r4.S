# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %rbx

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Load 0.2 into xmm0
    movsd   .LC0(%rip), %xmm0

    # Precompute n*8 for stride (bytes per row)
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r8       # r8 = n * 8 (bytes)

    # t = 0
    xorq    %r11, %r11

.tloop:
    cmpq    %r12, %r11
    jge     .done

    # ---- Pass 1: B[interior] from A ----
    movq    $1, %r10        # i = 1
    movq    %r13, %rax
    decq    %rax            # rax = n - 1 (exclusive upper bound for i and j)

.p1_i:
    cmpq    %rax, %r10
    jge     .p2_start

    # For row i, compute pointer to A[i][0]
    movq    %r13, %rcx
    imulq   %r10, %rcx      # rcx = i * n
    leaq    (%r14, %rcx, 8), %rbp   # rbp = &A[i][0]

    # Also compute pointer to B[i][0] for storing
    leaq    (%r15, %rcx, 8), %rsi   # rsi = &B[i][0]

    movq    $1, %r9         # j = 1
.p1_j:
    cmpq    %rax, %r9
    jge     .p1_i_next

    # rbx = &A[i][j]
    leaq    (%rbp, %r9, 8), %rbx     # &A[i][j]
    leaq    (%rsi, %r9, 8), %rdi     # &B[i][j]

    # Load five neighbors from A
    movsd   (%rbx), %xmm1             # center A[i][j]
    movsd   -8(%rbx), %xmm2           # left  A[i][j-1]
    movsd   8(%rbx), %xmm3            # right A[i][j+1]

    # below: &A[i+1][j] = rbx + n*8
    addq    %r8, %rbx                 # temporary: rbx + n*8
    movsd   (%rbx), %xmm4             # below  A[i+1][j]

    # above: &A[i-1][j] = rbx - n*8 (original rbx)
    subq    %r8, %rbx                 # restore rbx = &A[i][j]
    subq    %r8, %rbx                 # rbx = &A[i-1][j]
    movsd   (%rbx), %xmm5             # above  A[i-1][j]

    # Sum and scale
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to B[i][j]
    movsd   %xmm1, (%rdi)

    incq    %r9
    jmp     .p1_j
.p1_i_next:
    incq    %r10
    jmp     .p1_i

.p2_start:
    # ---- Pass 2: A[interior] from B ----
    movq    $1, %r10        # i = 1
    movq    %r13, %rax
    decq    %rax            # rax = n - 1

.p2_i:
    cmpq    %rax, %r10
    jge     .t_next

    # For row i, compute pointer to B[i][0]
    movq    %r13, %rcx
    imulq   %r10, %rcx      # rcx = i * n
    leaq    (%r15, %rcx, 8), %rbp   # rbp = &B[i][0]

    # Also compute pointer to A[i][0] for storing
    leaq    (%r14, %rcx, 8), %rsi   # rsi = &A[i][0]

    movq    $1, %r9         # j = 1
.p2_j:
    cmpq    %rax, %r9
    jge     .p2_i_next

    # rbx = &B[i][j]
    leaq    (%rbp, %r9, 8), %rbx     # &B[i][j]
    leaq    (%rsi, %r9, 8), %rdi     # &A[i][j]

    # Load five neighbors from B
    movsd   (%rbx), %xmm1             # center B[i][j]
    movsd   -8(%rbx), %xmm2           # left  B[i][j-1]
    movsd   8(%rbx), %xmm3            # right B[i][j+1]

    # below: &B[i+1][j] = rbx + n*8
    addq    %r8, %rbx                 # temporary: rbx + n*8
    movsd   (%rbx), %xmm4             # below  B[i+1][j]

    # above: &B[i-1][j] = rbx - n*8 (original rbx)
    subq    %r8, %rbx                 # restore rbx = &B[i][j]
    subq    %r8, %rbx                 # rbx = &B[i-1][j]
    movsd   (%rbx), %xmm5             # above  B[i-1][j]

    # Sum and scale
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to A[i][j]
    movsd   %xmm1, (%rdi)

    incq    %r9
    jmp     .p2_j
.p2_i_next:
    incq    %r10
    jmp     .p2_i

.t_next:
    incq    %r11
    jmp     .tloop

.done:
    popq    %rbx
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad   0x3FC999999999999A   # 0.2 as double

    .section .note.GNU-stack,"",@progbits
