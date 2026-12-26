    .text
    .globl jacobi2d
    .type jacobi2d, @function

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

    # Save original n in r12 (we'll use r12 for n, r13 for tsteps counter)
    movq    %rdi, %r13              # r13 = tsteps
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    # Compute n-2 for loop bounds
    movq    %r12, %r11
    subq    $2, %r11                # r11 = n-2 (loop max index)

    # Time loop counter
    xorl    %ebx, %ebx              # t = 0

.Ltime_loop:
    cmpq    %r13, %rbx
    jge     .Ldone

    # ================= STEP 1: B from A =================
    movq    $1, %r8                 # i = 1
.Li_loop_B:
    cmpq    %r11, %r8
    jg      .Lend_i_B

    # Compute i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax,8), %rsi     # rsi = &A[i*n]

    movq    $1, %r9                 # j = 1
.Lj_loop_B:
    cmpq    %r11, %r9
    jg      .Lend_j_B

    # Process 4 elements at a time (j, j+1, j+2, j+3)
    # Center
    leaq    (%rsi,%r9,8), %rax
    vmovupd (%rax), %ymm0

    # Left (j-1)
    leaq    -8(%rax), %rcx
    vmovupd (%rcx), %ymm1

    # Right (j+1)
    leaq    8(%rax), %rdx
    vmovupd (%rdx), %ymm2

    # Down (i+1)*n + j
    movq    %r12, %rcx
    shlq    $3, %rcx                # 8*n
    leaq    (%rsi,%rcx), %rdx       # &A[(i+1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm3

    # Up (i-1)*n + j
    subq    %rcx, %rsi              # rsi = &A[(i-1)*n]
    leaq    (%rsi,%r9,8), %rdx
    vmovupd (%rdx), %ymm4

    # Sum: center + left + right + down + up
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0

    # Store to B[i*n+j]
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rcx     # &B[i*n]
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    addq    $4, %r9
    jmp     .Lj_loop_B

.Lend_j_B:
    incq    %r8
    jmp     .Li_loop_B

.Lend_i_B:

    # ================= STEP 2: A from B =================
    movq    $1, %r8                 # i = 1
.Li_loop_A:
    cmpq    %r11, %r8
    jg      .Lend_i_A

    # Compute i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rsi     # rsi = &B[i*n]

    movq    $1, %r9                 # j = 1
.Lj_loop_A:
    cmpq    %r11, %r9
    jg      .Lend_j_A

    # Center
    leaq    (%rsi,%r9,8), %rax
    vmovupd (%rax), %ymm0

    # Left
    leaq    -8(%rax), %rcx
    vmovupd (%rcx), %ymm1

    # Right
    leaq    8(%rax), %rdx
    vmovupd (%rdx), %ymm2

    # Down
    movq    %r12, %rcx
    shlq    $3, %rcx
    leaq    (%rsi,%rcx), %rdx
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm3

    # Up
    subq    %rcx, %rsi
    leaq    (%rsi,%r9,8), %rdx
    vmovupd (%rdx), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0

    # Store to A[i*n+j]
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax,8), %rcx     # &A[i*n]
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)

    addq    $4, %r9
    jmp     .Lj_loop_A

.Lend_j_A:
    incq    %r8
    jmp     .Li_loop_A

.Lend_i_A:

    incq    %rbx                    # t++
    jmp     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lc0p2:
    .double 0.2, 0.2, 0.2, 0.2
.size jacobi2d, .-jacobi2d
