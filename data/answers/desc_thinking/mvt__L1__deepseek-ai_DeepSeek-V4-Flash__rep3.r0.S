.globl mvt
.text

mvt:
    # Function signature:
    # void mvt(long n, double *x1, double *x2, 
    #          const double *y_1, const double *y_2, const double *A)
    #
    # Registers:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack

    # Save parameters we need later
    mov %rdi, %r10        # n
    mov %rsi, %r11        # x1 base
    mov %rdx, %r12        # x2 base
    mov %rcx, %r13        # y_1 base
    mov %r8,  %r14        # y_2 base
    mov %r9,  %r15        # A base

    # if n == 0, return (though n >= 1 by contract, but safe)
    test %r10, %r10
    jz .Ldone

    # Compute n*n as 64-bit just in case
    mov %r10, %rax
    imul %r10, %rax       # rax = n*n

    # ---- Part 1: x1[i] += sum_j A[i][j] * y_1[j] ----
    xor %rbx, %rbx        # i = 0 (row index)
.Lrow_loop:
    cmp %r10, %rbx
    jge .Lend_row_loop

    # Load x1[i]
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xor %rcx, %rcx               # j = 0 (column index)
    mov %rbx, %rax
    imul %r10, %rax              # rax = i*n

.Lcol_loop1:
    cmp %r10, %rcx
    jge .Lend_col_loop1

    # Offset for A[i*n + j]
    lea (%rax,%rcx), %rdx
    shl $3, %rdx                 # * 8

    movsd (%r15,%rdx), %xmm1     # A[i][j]
    movsd (%r13,%rcx,8), %xmm2   # y_1[j]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # sum += A[i][j] * y_1[j]

    inc %rcx
    jmp .Lcol_loop1
.Lend_col_loop1:

    # x1[i] += sum
    movsd (%r11,%rbx,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    movsd %xmm2, (%r11,%rbx,8)

    inc %rbx
    jmp .Lrow_loop
.Lend_row_loop:

    # ---- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ----
    xor %rbx, %rbx        # i = 0 (column index)
.Lcol_loop2:
    cmp %r10, %rbx
    jge .Lend_col_loop2

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xor %rcx, %rcx               # j = 0 (row index)

.Lrow_loop2:
    cmp %r10, %rcx
    jge .Lend_row_loop2

    # Offset for A[j*n + i]
    mov %rcx, %rax
    imul %r10, %rax
    add %rbx, %rax
    shl $3, %rax

    movsd (%r15,%rax), %xmm1      # A[j][i]
    movsd (%r14,%rcx,8), %xmm2    # y_2[j]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rcx
    jmp .Lrow_loop2
.Lend_row_loop2:

    # x2[i] += sum
    movsd (%r12,%rbx,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    movsd %xmm2, (%r12,%rbx,8)

    inc %rbx
    jmp .Lcol_loop2
.Lend_col_loop2:

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
