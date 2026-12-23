# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# void jacobi2d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 16
L_const_02:
    .quad 0x3FC999999999999A   # 0.2 as double
    .quad 0x3FC999999999999A   # 0.2 as double

    .section .text

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %rbp          # rbp = B

    movupd  L_const_02(%rip), %xmm7  # load 0.2, 0.2

    testq   %r12, %r12
    jle     L_epilogue

    movq    %r14, %r15
    decq    %r15                  # r15 = n - 1

    # Compute stride = n * 8 once
    movq    %r14, %rax
    salq    $3, %rax              # rax = n * 8 (stride in bytes)

L_time_loop:
    # Pass 1: B = f(A)
    movq    $1, %r13              # i = 1

L_row_loop_AB:
    cmpq    %r15, %r13
    jge     L_row_done_AB

    # row_offset = i * stride
    imulq   %r13, %rax, %r8       # r8 = i * n * 8

    # Pointers
    leaq    (%rbx, %r8), %r10     # A_curr
    leaq    (%r10), %r11
    subq    %rax, %r11            # A_prev = A_curr - stride
    leaq    (%r10), %rdi
    addq    %rax, %rdi            # A_next = A_curr + stride
    leaq    (%rbp, %r8), %rcx     # B_curr

    movq    $1, %r9               # j = 1

L_col_loop_AB:
    # Check if we can process 2 columns: j + 1 < n - 1 => j < n - 2
    leaq    1(%r9), %r11          # r11 = j + 1 (temporary, we'll restore)
    cmpq    %r15, %r11
    jge     L_col_tail_AB

    # rdx = j * 8
    movq    %r9, %rdx
    salq    $3, %rdx

    # Load 5 pairs
    movupd  (%r10, %rdx), %xmm0
    movupd  -8(%r10, %rdx), %xmm1
    movupd  8(%r10, %rdx), %xmm2
    movupd  (%r11, %rdx), %xmm3    # Wait, r11 was used as j+1! Need to fix.
    
    # Let me re-think register usage more carefully.
    # I'll use r10=A_curr, r11=A_prev, rdi=A_next, rcx=B_curr
    # And use rax for stride, r8 for row_offset, rdx for col_offset, r9 for j

    # Let me redo this properly with clean register usage.

L_col_loop_AB:
    # j < n-2 check: j+1 < r15
    movq    %r9, %rax
    incq    %rax                  # rax = j+1
    cmpq    %r15, %rax
    jge     L_col_tail_AB

    movq    %r9, %rdx
    salq    $3, %rdx              # rdx = j*8

    movupd  (%r10, %rdx), %xmm0   # A[i][j], A[i][j+1]
    movupd  -8(%r10, %rdx), %xmm1 # A[i][j-1], A[i][j]
    movupd  8(%r10, %rdx), %xmm2  # A[i][j+1], A[i][j+2]
    movupd  (%r11, %rdx), %xmm3   # A[i-1][j], A[i-1][j+1]
    movupd  (%rdi, %rdx), %xmm4   # A[i+1][j], A[i+1][j+1]

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    mulpd   %xmm7, %xmm0
    movupd  %xmm0, (%rcx, %rdx)

    addq    $2, %r9
    jmp     L_col_loop_AB

L_col_tail_AB:
    cmpq    %r15, %r9
    jge     L_row_increment_AB

    movq    %r9, %rdx
    salq    $3, %rdx

    movsd   (%r10, %rdx), %xmm0
    addsd   -8(%r10, %rdx), %xmm0
    addsd   8(%r10, %rdx), %xmm0
    addsd   (%r11, %rdx), %xmm0
    addsd   (%rdi, %rdx), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rcx, %rdx)

L_row_increment_AB:
    incq    %r13
    jmp     L_row_loop_AB

L_row_done_AB:
    # Pass 2: A = f(B)
    movq    $1, %r13              # i = 1

L_row_loop_BA:
    cmpq    %r15, %r13
    jge     L_time_loop_decrement

    imulq   %r13, %rax, %r8       # r8 = i * n * 8

    leaq    (%rbp, %r8), %r10     # B_curr (source)
    leaq    (%r10), %r11
    subq    %rax, %r11            # B_prev
    leaq    (%r10), %rdi
    addq    %rax, %rdi            # B_next
    leaq    (%rbx, %r8), %rcx     # A_curr (dest)

    movq    $1, %r9               # j = 1

L_col_loop_BA:
    movq    %r9, %rax
    incq    %rax
    cmpq    %r15, %rax
    jge     L_col_tail_BA

    movq    %r9, %rdx
    salq    $3, %rdx

    movupd  (%r10, %rdx), %xmm0
    movupd  -8(%r10, %rdx), %xmm1
    movupd  8(%r10, %rdx), %xmm2
    movupd  (%r11, %rdx), %xmm3
    movupd  (%rdi, %rdx), %xmm4

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    mulpd   %xmm7, %xmm0
    movupd  %xmm0, (%rcx, %rdx)

    addq    $2, %r9
    jmp     L_col_loop_BA

L_col_tail_BA:
    cmpq    %r15, %r9
    jge     L_row_increment_BA

    movq    %r9, %rdx
    salq    $3, %rdx

    movsd   (%r10, %rdx), %xmm0
    addsd   -8(%r10, %rdx), %xmm0
    addsd   8(%r10, %rdx), %xmm0
    addsd   (%r11, %rdx), %xmm0
    addsd   (%rdi, %rdx), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rcx, %rdx)

L_row_increment_BA:
    incq    %r13
    jmp     L_row_loop_BA

L_time_loop_decrement:
    decq    %r12
    cmpq    $0, %r12
    jg      L_time_loop

L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
