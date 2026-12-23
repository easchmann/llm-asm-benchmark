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

    movq    %rdi, %r13              # r13 = tsteps
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = B

    # Compute n-2 for loop bounds
    movq    %r12, %r11
    subq    $2, %r11                # r11 = n-2 (max index for interior)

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

    # Check if we can process 4 elements at a time (j+3 <= n-2)
    leaq    3(%r9), %rcx
    cmpq    %r11, %rcx
    jg      .Lscalar_B

    # Process 4 elements: j, j+1, j+2, j+3
    leaq    (%rsi,%r9,8), %rax     # &A[i*n+j]
    
    # Center
    vmovupd (%rax), %ymm0
    
    # Left (j-1)
    leaq    -8(%rax), %rcx
    vmovupd (%rcx), %ymm1
    
    # Right (j+1)
    leaq    8(%rax), %rdx
    vmovupd (%rdx), %ymm2
    
    # Down: &A[(i+1)*n+j]
    movq    %r12, %rcx
    shlq    $3, %rcx                # 8*n
    leaq    (%rsi,%rcx), %rdx       # &A[(i+1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm3
    
    # Up: &A[(i-1)*n+j]
    movq    %rsi, %rdx
    subq    %rcx, %rdx              # &A[(i-1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm4
    
    # Sum
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    
    # Multiply by 0.2
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0
    
    # Store to B
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rcx     # &B[i*n]
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)
    
    addq    $4, %r9
    jmp     .Lj_loop_B

.Lscalar_B:
    # Process one element at a time
    leaq    (%rsi,%r9,8), %rax     # &A[i*n+j]
    
    vmovsd  (%rax), %xmm0          # center
    vmovsd  -8(%rax), %xmm1        # left
    vmovsd  8(%rax), %xmm2         # right
    
    movq    %r12, %rcx
    shlq    $3, %rcx
    leaq    (%rsi,%rcx), %rdx       # &A[(i+1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovsd  (%rdx), %xmm3          # down
    
    movq    %rsi, %rdx
    subq    %rcx, %rdx
    leaq    (%rdx,%r9,8), %rdx
    vmovsd  (%rdx), %xmm4          # up
    
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .Lc0p2_s(%rip), %xmm0, %xmm0
    
    # Store to B
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rcx
    leaq    (%rcx,%r9,8), %rdx
    vmovsd  %xmm0, (%rdx)
    
    incq    %r9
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

    # Check if we can process 4 elements at a time
    leaq    3(%r9), %rcx
    cmpq    %r11, %rcx
    jg      .Lscalar_A

    # Process 4 elements
    leaq    (%rsi,%r9,8), %rax     # &B[i*n+j]
    
    vmovupd (%rax), %ymm0          # center
    leaq    -8(%rax), %rcx
    vmovupd (%rcx), %ymm1          # left
    leaq    8(%rax), %rdx
    vmovupd (%rdx), %ymm2          # right
    
    movq    %r12, %rcx
    shlq    $3, %rcx
    leaq    (%rsi,%rcx), %rdx      # &B[(i+1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm3          # down
    
    movq    %rsi, %rdx
    subq    %rcx, %rdx
    leaq    (%rdx,%r9,8), %rdx
    vmovupd (%rdx), %ymm4          # up
    
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  .Lc0p2(%rip), %ymm0, %ymm0
    
    # Store to A
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax,8), %rcx
    leaq    (%rcx,%r9,8), %rdx
    vmovupd %ymm0, (%rdx)
    
    addq    $4, %r9
    jmp     .Lj_loop_A

.Lscalar_A:
    leaq    (%rsi,%r9,8), %rax     # &B[i*n+j]
    
    vmovsd  (%rax), %xmm0          # center
    vmovsd  -8(%rax), %xmm1        # left
    vmovsd  8(%rax), %xmm2         # right
    
    movq    %r12, %rcx
    shlq    $3, %rcx
    leaq    (%rsi,%rcx), %rdx       # &B[(i+1)*n]
    leaq    (%rdx,%r9,8), %rdx
    vmovsd  (%rdx), %xmm3          # down
    
    movq    %rsi, %rdx
    subq    %rcx, %rdx
    leaq    (%rdx,%r9,8), %rdx
    vmovsd  (%rdx), %xmm4          # up
    
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .Lc0p2_s(%rip), %xmm0, %xmm0
    
    # Store to A
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax,8), %rcx
    leaq    (%rcx,%r9,8), %rdx
    vmovsd  %xmm0, (%rdx)
    
    incq    %r9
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
.Lc0p2_s:
    .double 0.2
.Lend_jacobi2d:
.size jacobi2d, .Lend_jacobi2d - jacobi2d
