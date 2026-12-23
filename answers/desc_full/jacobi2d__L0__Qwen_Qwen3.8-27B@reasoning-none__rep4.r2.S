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

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Load 0.2
    movsd   .LC0(%rip), %xmm0

    # Precompute n*8 for stride
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r8       # r8 = n * 8 (bytes)

    # t = 0
    xorq    %r11, %r11

.tloop:
    cmpq    %r12, %r11
    jge     .done

    # ---- Pass 1: B[interior] from A ----
    movq    $1, %r10        # i
    movq    %r13, %rax
    decq    %rax            # rax = n - 1 (upper bound, exclusive)

.p1_i:
    cmpq    %rax, %r10
    jge     .p2_start

    # For each i, precompute A base row pointer: A + i*n
    # We'll iterate j from 1 to n-2
    movq    %r13, %rcx
    imulq   %r10, %rcx      # rcx = i * n
    leaq    (%r14, %rcx, 8), %rbp   # rbp = &A[i][0]

    movq    $1, %r9         # j
.p1_j:
    cmpq    %rax, %r9
    jge     .p1_i_next

    # base = rbp + j*8
    leaq    (%rbp, %r9, 8), %rbx     # rbx = &A[i][j]

    # Load five neighbors
    movsd   (%rbx), %xmm1             # center
    movsd   -8(%rbx), %xmm2           # left
    movsd   8(%rbx), %xmm3            # right

    # below: &A[i+1][j] = rbx + n*8
    movq    %r8, %rax
    addq    %rax, %rcx                # rcx = rbx + n*8
    movsd   (%rcx), %xmm4             # below

    # above: &A[i-1][j] = rbx - n*8
    subq    %rax, %rcx                # rcx = rbx - n*8
    movsd   (%rcx), %xmm5             # above

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to B[i][j]
    # B base row: B + i*n
    movq    %r13, %rcx
    imulq   %r10, %rcx
    leaq    (%r15, %rcx, 8), %rcx
    leaq    (%rcx, %r9, 8), %rcx
    movsd   %xmm1, (%rcx)

    incq    %r9
    jmp     .p1_j
.p1_i_next:
    incq    %r10
    jmp     .p1_i

.p2_start:
    # ---- Pass 2: A[interior] from B ----
    movq    $1, %r10        # i
    movq    %r13, %rax
    decq    %rax            # rax = n - 1

.p2_i:
    cmpq    %rax, %r10
    jge     .t_next

    # B base row
    movq    %r13, %rcx
    imulq   %r10, %rcx
    leaq    (%r15, %rcx, 8), %rbp   # rbp = &B[i][0]

    movq    $1, %r9         # j
.p2_j:
    cmpq    %rax, %r9
    jge     .p2_i_next

    leaq    (%rbp, %r9, 8), %rbx    # rbx = &B[i][j]

    movsd   (%rbx), %xmm1           # center
    movsd   -8(%rbx), %xmm2         # left
    movsd   8(%rbx), %xmm3          # right

    # below: &B[i+1][j] = rbx + n*8
    movq    %r8, %rax
    addq    %rax, %rcx                # rcx = rbx + n*8
    movsd   (%rcx), %xmm4             # below

    # above: &B[i-1][j] = rbx - n*8
    subq    %rax, %rcx                # rcx = rbx - n*8
    movsd   (%rcx), %xmm5             # above

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1

    # Store to A[i][j]
    movq    %r13, %rcx
    imulq   %r10, %rcx
    leaq    (%r14, %rcx, 8), %rcx
    leaq    (%rcx, %r9, 8), %rcx
    movsd   %xmm1, (%rcx)

    incq    %r9
    jmp     .p2_j
.p2_i_next:
    incq    %r10
    jmp     .p2_i

.t_next:
    incq    %r11
    jmp     .tloop

.done:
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
