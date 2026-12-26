    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r9       # tsteps
    movq    %rsi, %r8       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B

    # Check n >= 3
    cmpq    $3, %r8
    jl      .done

    # Constants
    movapd   .L05(%rip), %xmm8    # {0.2, 0.2}

    # Main loop over timesteps
    movq    $0, %r12
.L_tstep_loop:
    cmpq    %r9, %r12
    jge     .done

    # First update: B from A
    # Process interior rows 1 to n-2 (inclusive)
    movq    $1, %r13              # row index i
.L_row_b:
    cmpq    $1, %r8
    jle     .after_b
    leaq    -1(%r8), %rax
    cmpq    %rax, %r13
    jge     .after_b

    # Compute row base offsets
    movq    %r13, %rbx
    imulq   %r8, %rbx            # i * n
    leaq    -1(%r8), %rax        # n-2 (last interior col)

    # Process interior columns 1 to n-2
    movq    $1, %r14              # column index j
.L_col_b:
    cmpq    %rax, %r14
    jge     .next_row_b

    # A[i][j] = A + (i*n+j)
    movq    %rbx, %r15
    addq    %r14, %r15            # i*n + j

    # Load A[i][j-1], A[i][j], A[i][j+1]
    movsd   -8(%r10,%r15,8), %xmm0
    movsd   (%r10,%r15,8), %xmm1
    movsd   8(%r10,%r15,8), %xmm2

    # Load A[i-1][j] = A + ((i-1)*n + j)
    movq    %r13, %rsi
    decq    %rsi
    imulq   %r8, %rsi
    addq    %r14, %rsi
    movsd   (%r10,%rsi,8), %xmm3

    # Load A[i+1][j] = A + ((i+1)*n + j)
    movq    %r13, %rbp
    incq    %rbp
    imulq   %r8, %rbp
    addq    %r14, %rbp
    movsd   (%r10,%rbp,8), %xmm4

    # Sum: A[i][j] + neighbors
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm1

    # Store to B[i][j]
    movsd   %xmm1, (%r11,%r15,8)

    incq    %r14
    jmp     .L_col_b

.next_row_b:
    incq    %r13
    jmp     .L_row_b
.after_b:

    # Second update: A from B
    movq    $1, %r13
.L_row_a:
    leaq    -1(%r8), %rax
    cmpq    %rax, %r13
    jge     .after_a

    movq    %r13, %rbx
    imulq   %r8, %rbx            # i * n
    leaq    -1(%r8), %rax

    movq    $1, %r14
.L_col_a:
    cmpq    %rax, %r14
    jge     .next_row_a

    movq    %rbx, %r15
    addq    %r14, %r15            # i*n + j

    # Load B[i][j-1], B[i][j], B[i][j+1]
    movsd   -8(%r11,%r15,8), %xmm0
    movsd   (%r11,%r15,8), %xmm1
    movsd   8(%r11,%r15,8), %xmm2

    # B[i-1][j]
    movq    %r13, %rsi
    decq    %rsi
    imulq   %r8, %rsi
    addq    %r14, %rsi
    movsd   (%r11,%rsi,8), %xmm3

    # B[i+1][j]
    movq    %r13, %rbp
    incq    %rbp
    imulq   %r8, %rbp
    addq    %r14, %rbp
    movsd   (%r11,%rbp,8), %xmm4

    # Sum
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    mulsd   %xmm8, %xmm1

    # Store to A[i][j]
    movsd   %xmm1, (%r10,%r15,8)

    incq    %r14
    jmp     .L_col_a

.next_row_a:
    incq    %r13
    jmp     .L_row_a
.after_a:

    incq    %r12
    jmp     .L_tstep_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.align 16
.L05:
    .double 0.2
    .double 0.2
    .text
