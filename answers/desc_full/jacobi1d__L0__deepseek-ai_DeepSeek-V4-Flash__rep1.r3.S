    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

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
    
    # Save arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B
    
    # Precompute n-1 (upper bound for inner loops)
    leaq    -1(%r13), %rbx      # n-1
    
    # Main time loop
    xorl    %edi, %edi          # t = 0
.Ltime_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    # ---------- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    
    # Vectorized part: while i+3 <= n-2, i.e., i <= n-5
    leaq    -5(%r13), %rax      # max vector index
    cmpq    $1, %rax
    jl      .Lfirst_scalar      # if no room for vector
    
.Lfirst_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lfirst_scalar      # if i > max_vec_index, go scalar
    
    # Load A[i-1], A[i], A[i+1] for 4 lanes
    leaq    -1(%r14,%rcx,8), %r8   # &A[i-1]
    leaq    (%r14,%rcx,8), %r9     # &A[i]
    leaq    1(%r14,%rcx,8), %r10   # &A[i+1]
    
    vmovupd (%r8), %ymm0       # A[i-1..i+2]
    vmovupd (%r9), %ymm1       # A[i..i+3]
    vmovupd (%r10), %ymm2      # A[i+1..i+4]
    
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3   # sum
    
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    
    leaq    (%r15,%rcx,8), %r11   # &B[i]
    vmovupd %ymm3, (%r11)
    
    addq    $4, %rcx
    jmp     .Lfirst_vec_loop

.Lfirst_scalar:
    # Scalar remainder
    cmpq    %rbx, %rcx
    jge     .Lfirst_done        # if i >= n-1 stop
    
    # B[i] = (A[i-1]+A[i]+A[i+1])/3.0
    leaq    -1(%r14,%rcx,8), %r8
    movsd   (%r8), %xmm0
    leaq    (%r14,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r14,%rcx,8), %r10
    addsd   (%r10), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    leaq    (%r15,%rcx,8), %r11
    movsd   %xmm0, (%r11)
    
    incq    %rcx
    jmp     .Lfirst_scalar

.Lfirst_done:

    # ---------- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----------
    movq    $1, %rcx            # i = 1
    
    # Vectorized part
    leaq    -5(%r13), %rax
    cmpq    $1, %rax
    jl      .Lsecond_scalar
    
.Lsecond_vec_loop:
    cmpq    %rax, %rcx
    jg      .Lsecond_scalar
    
    leaq    -1(%r15,%rcx,8), %r8   # &B[i-1]
    leaq    (%r15,%rcx,8), %r9     # &B[i]
    leaq    1(%r15,%rcx,8), %r10   # &B[i+1]
    
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    
    leaq    (%r14,%rcx,8), %r11
    vmovupd %ymm3, (%r11)
    
    addq    $4, %rcx
    jmp     .Lsecond_vec_loop

.Lsecond_scalar:
    cmpq    %rbx, %rcx
    jge     .Lsecond_done
    
    leaq    -1(%r15,%rcx,8), %r8
    movsd   (%r8), %xmm0
    leaq    (%r15,%rcx,8), %r9
    addsd   (%r9), %xmm0
    leaq    1(%r15,%rcx,8), %r10
    addsd   (%r10), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    leaq    (%r14,%rcx,8), %r11
    movsd   %xmm0, (%r11)
    
    incq    %rcx
    jmp     .Lsecond_scalar

.Lsecond_done:
    # Increment t
    incq    %rdi
    jmp     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333333333333333
