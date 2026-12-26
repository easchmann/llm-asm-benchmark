    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Compute loop bounds
    leaq    -1(%r13), %r8       # r8 = n-1
    leaq    -2(%r13), %r9       # r9 = n-2 (though we use n-1 as upper bound for j)

    # Outer loop over tsteps
    testq   %r12, %r12
    jle     .Ldone

.Ltloop:
    # ---- Phase 1: Update B from A ----
    movq    $1, %rbx            # i = 1
.Li_loop_B:
    cmpq    %r8, %rbx
    jge     .Lphase2

    # Compute base index: i*n
    movq    %rbx, %rax
    imulq   %r13, %rax          # rax = i*n

    movq    $1, %rcx            # j = 1
.Lj_loop_B:
    cmpq    %r8, %rcx
    jge     .Lnext_i_B

    # Compute address of A[i][j]
    movq    %rax, %rdx
    addq    %rcx, %rdx
    shlq    $3, %rdx            # *8
    addq    %r14, %rdx          # address of A[i][j]

    # Load and sum the five values from A
    movsd   (%rdx), %xmm0       # A[i][j]
    movsd   -8(%rdx), %xmm1     # A[i][j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%rdx), %xmm1      # A[i][j+1]
    addsd   %xmm1, %xmm0

    # (i-1)*n + j
    movq    %rax, %rsi
    subq    %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    # (i+1)*n + j
    movq    %rax, %rsi
    addq    %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r14, %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    # Scale by 0.2
    movsd   .Lfactor(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    movq    %rax, %rdx
    addq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx
    movsd   %xmm0, (%rdx)

    incq    %rcx
    jmp     .Lj_loop_B

.Lnext_i_B:
    incq    %rbx
    jmp     .Li_loop_B

.Lphase2:
    # ---- Phase 2: Update A from B ----
    movq    $1, %rbx            # i = 1
.Li_loop_A:
    cmpq    %r8, %rbx
    jge     .Ldone_t

    movq    %rbx, %rax
    imulq   %r13, %rax          # rax = i*n

    movq    $1, %rcx            # j = 1
.Lj_loop_A:
    cmpq    %r8, %rcx
    jge     .Lnext_i_A

    # Compute address of B[i][j]
    movq    %rax, %rdx
    addq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx          # address of B[i][j]

    # Load and sum five values from B
    movsd   (%rdx), %xmm0
    movsd   -8(%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rdx), %xmm1
    addsd   %xmm1, %xmm0

    # (i-1)*n + j
    movq    %rax, %rsi
    subq    %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r15, %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    # (i+1)*n + j
    movq    %rax, %rsi
    addq    %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %r15, %rsi
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0

    # Scale by 0.2
    movsd   .Lfactor(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i][j]
    movq    %rax, %rdx
    addq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %r14, %rdx
    movsd   %xmm0, (%rdx)

    incq    %rcx
    jmp     .Lj_loop_A

.Lnext_i_A:
    incq    %rbx
    jmp     .Li_loop_A

.Ldone_t:
    decq    %r12
    jnz     .Ltloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .section .rodata
.Lfactor:
    .double 0.2
