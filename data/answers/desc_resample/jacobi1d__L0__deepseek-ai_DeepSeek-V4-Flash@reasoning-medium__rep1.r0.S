    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Load constant 3.0 into xmm4
    movsd   .Lthree(%rip), %xmm4

    # r9 = n-1  (loop bound: i < n-1)
    leaq    -1(%rsi), %r9

.Louter:
    testq   %rdi, %rdi
    jz      .Ldone

    # --- Compute B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    movq    $1, %r8
    jmp     .L_B_cond
.L_B_loop:
    movsd   -8(%rdx, %r8, 8), %xmm0   # A[i-1]
    movsd   (%rdx, %r8, 8), %xmm1     # A[i]
    movsd   8(%rdx, %r8, 8), %xmm2    # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rcx, %r8, 8)     # B[i]
    incq    %r8
.L_B_cond:
    cmpq    %r9, %r8
    jl      .L_B_loop

    # --- Compute A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    movq    $1, %r8
    jmp     .L_A_cond
.L_A_loop:
    movsd   -8(%rcx, %r8, 8), %xmm0   # B[i-1]
    movsd   (%rcx, %r8, 8), %xmm1     # B[i]
    movsd   8(%rcx, %r8, 8), %xmm2    # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdx, %r8, 8)     # A[i]
    incq    %r8
.L_A_cond:
    cmpq    %r9, %r8
    jl      .L_A_loop

    decq    %rdi
    jnz     .Louter

.Ldone:
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
    .size jacobi1d, .-jacobi1d
