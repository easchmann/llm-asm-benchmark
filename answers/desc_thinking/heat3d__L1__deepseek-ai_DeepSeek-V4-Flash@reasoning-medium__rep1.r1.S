    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # strides
    movq %r13, %rax
    imulq %r13, %rax         # n*n
    movq %rax, %rbx
    shlq $3, %rbx            # i_stride = n*n*8
    movq %r13, %rbp
    shlq $3, %rbp            # j_stride = n*8

    # constants
    movsd .LC0(%rip), %xmm8  # 0.125
    movsd .LC1(%rip), %xmm9  # 6.0

    xorq %rdi, %rdi          # t = 0
.Lt_loop:
    cmpq %r12, %rdi
    jge .Lt_end

    # --- Phase 1: B[i][j][k] = f(A) ---
    movq $1, %r8             # i = 1
.Li_loop1:
    leaq 1(%r8), %rax
    cmpq %r13, %rax
    jge .Li_end1

    movq $1, %r9             # j = 1
.Lj_loop1:
    leaq 1(%r9), %rax
    cmpq %r13, %rax
    jge .Lj_end1

    movq $1, %r10            # k = 1
.Lk_loop1:
    leaq 1(%r10), %rax
    cmpq %r13, %rax
    jge .Lk_end1

    # offset = ((i*n + j)*n + k) * 8
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax

    movsd (%r14,%rax), %xmm0   # A[i][j][k]

    # neighbors
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r14,%rcx), %xmm1   # A[i+1][j][k]
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r14,%rcx), %xmm2   # A[i-1][j][k]
    movq %rax, %rcx
    addq %rbp, %rcx
    movsd (%r14,%rcx), %xmm3   # A[i][j+1][k]
    movq %rax, %rcx
    subq %rbp, %rcx
    movsd (%r14,%rcx), %xmm4   # A[i][j-1][k]
    leaq 8(%rax), %rcx
    movsd (%r14,%rcx), %xmm5   # A[i][j][k+1]
    leaq -8(%rax), %rcx
    movsd (%r14,%rcx), %xmm6   # A[i][j][k-1]

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    movsd %xmm0, %xmm7
    mulsd %xmm9, %xmm7         # 6*A
    subsd %xmm7, %xmm1         # (sum - 6*A)
    mulsd %xmm8, %xmm1         # * 0.125
    addsd %xmm0, %xmm1         # + A

    movsd %xmm1, (%r15,%rax)   # B[i][j][k] = result

    incq %r10
    jmp .Lk_loop1
.Lk_end1:
    incq %r9
    jmp .Lj_loop1
.Lj_end1:
    incq %r8
    jmp .Li_loop1
.Li_end1:

    # --- Phase 2: A[i][j][k] = f(B) ---
    movq $1, %r8             # i = 1
.Li_loop2:
    leaq 1(%r8), %rax
    cmpq %r13, %rax
    jge .Li_end2

    movq $1, %r9             # j = 1
.Lj_loop2:
    leaq 1(%r9), %rax
    cmpq %r13, %rax
    jge .Lj_end2

    movq $1, %r10            # k = 1
.Lk_loop2:
    leaq 1(%r10), %rax
    cmpq %r13, %rax
    jge .Lk_end2

    # offset
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax

    movsd (%r15,%rax), %xmm0   # B[i][j][k]

    # neighbors
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r15,%rcx), %xmm1   # B[i+1][j][k]
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r15,%rcx), %xmm2   # B[i-1][j][k]
    movq %rax, %rcx
    addq %rbp, %rcx
    movsd (%r15,%rcx), %xmm3   # B[i][j+1][k]
    movq %rax, %rcx
    subq %rbp, %rcx
    movsd (%r15,%rcx), %xmm4   # B[i][j-1][k]
    leaq 8(%rax), %rcx
    movsd (%r15,%rcx), %xmm5   # B[i][j][k+1]
    leaq -8(%rax), %rcx
    movsd (%r15,%rcx), %xmm6   # B[i][j][k-1]

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    movsd %xmm0, %xmm7
    mulsd %xmm9, %xmm7
    subsd %xmm7, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm0, %xmm1

    movsd %xmm1, (%r14,%rax)   # A[i][j][k] = result

    incq %r10
    jmp .Lk_loop2
.Lk_end2:
    incq %r9
    jmp .Lj_loop2
.Lj_end2:
    incq %r8
    jmp .Li_loop2
.Li_end2:

    incq %rdi
    jmp .Lt_loop
.Lt_end:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .p2align 3
.LC0: .double 0.125
.LC1: .double 6.0

    .section .note.GNU-stack,"",@progbits
