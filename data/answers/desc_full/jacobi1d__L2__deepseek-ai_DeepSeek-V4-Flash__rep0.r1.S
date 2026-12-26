    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Interior size = n-2
    subq    $2, %r13            # r13 = n-2

    # Handle n-2 == 0 case (shouldn't happen since n>=3, but safe)
    cmpq    $0, %r13
    jle     .Ldone

    # Loop over steps
    movq    %r12, %r10          # step counter
.Lstep_loop:
    # Step 1: B[1..n-2] = (A[0..n-3] + A[1..n-2] + A[2..n-1]) / 3
    
    # Vector part: process 4 elements at a time, from i=1 to i<=n-3
    # That means we process elements 1..n-3 (if n-3 >= 1)
    movq    $1, %r11            # i = 1
    leaq    -3(%r13), %rax      # n-5 (last vector i = n-5)
    cmpq    $1, %rax
    jl      .Lscalar1_start     # if n-5 < 1, skip vector
    
    # Loop i from 1 to n-5 inclusive, step 4
.Lvec1:
    # Load A[i-1..i+2] (4 doubles) - these go to B[i..i+3]
    vmovupd -8(%r14, %r11, 8), %ymm0   # A[i-1..i+2]
    vmovupd 0(%r14, %r11, 8), %ymm1     # A[i..i+3]  
    vmovupd 8(%r14, %r11, 8), %ymm2     # A[i+1..i+4]
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    
    vmovupd %ymm3, 0(%r15, %r11, 8)     # B[i..i+3]
    
    addq    $4, %r11
    leaq    -3(%r13), %rax
    cmpq    %r11, %rax
    jge     .Lvec1

.Lscalar1_start:
    # Scalar tail for step 1, from i=r11 to n-2
.Lscalar1:
    cmpq    %r13, %r11
    jge     .Lstep2_start   # if i > n-2, done with step 1
    
    movq    %r11, %rax
    vmovsd  -8(%r14, %rax, 8), %xmm0    # A[i-1]
    vmovsd  0(%r14, %rax, 8), %xmm1     # A[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  8(%r14, %rax, 8), %xmm1     # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r15, %rax, 8)     # B[i]
    
    incq    %r11
    jmp     .Lscalar1

.Lstep2_start:
    # Step 2: A[1..n-2] = (B[0..n-3] + B[1..n-2] + B[2..n-1]) / 3
    
    movq    $1, %r11            # i = 1
    leaq    -3(%r13), %rax      # n-5
    cmpq    $1, %rax
    jl      .Lscalar2_start
    
    # Vector loop for step 2
.Lvec2:
    vmovupd -8(%r15, %r11, 8), %ymm0   # B[i-1..i+2]
    vmovupd 0(%r15, %r11, 8), %ymm1     # B[i..i+3]
    vmovupd 8(%r15, %r11, 8), %ymm2     # B[i+1..i+4]
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    
    vmovupd %ymm3, 0(%r14, %r11, 8)     # A[i..i+3]
    
    addq    $4, %r11
    leaq    -3(%r13), %rax
    cmpq    %r11, %rax
    jge     .Lvec2

.Lscalar2_start:
.Lscalar2:
    cmpq    %r13, %r11
    jge     .Lstep_done
    
    movq    %r11, %rax
    vmovsd  -8(%r15, %rax, 8), %xmm0    # B[i-1]
    vmovsd  0(%r15, %rax, 8), %xmm1     # B[i]
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  8(%r15, %rax, 8), %xmm1     # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14, %rax, 8)     # A[i]
    
    incq    %r11
    jmp     .Lscalar2

.Lstep_done:
    decq    %r10
    jnz     .Lstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lone_third:
    .double 0.333333333333333333333333333333333
.Lthree:
    .double 3.0
