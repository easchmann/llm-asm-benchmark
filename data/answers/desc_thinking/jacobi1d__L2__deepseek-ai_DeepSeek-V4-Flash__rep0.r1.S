    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Check tsteps > 0
    movq    %rdi, %r8           # r8 = tsteps
    testq   %r8, %r8
    jle     .Ldone
    
    # Set up constants
    vbroadcastsd .Lone_third(%rip), %ymm14   # ymm14 = 1/3
    
    # Compute number of interior points: n-2
    leaq    -2(%rsi), %rax      # rax = n-2
    movq    %rax, %r9           # r9 = n-2 (loop bound)
    
    # Main tsteps loop
.Ltstep_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1])/3 for i=1..n-2
    movq    %rdx, %r10          # r10 = A source
    movq    %rcx, %r11          # r11 = B dest
    
    movq    $1, %rsi            # i = 1
    
    # Vector: while i <= n-9 (8 elements at a time)
    leaq    -8(%rax), %r12      # r12 = n-10
    cmpq    $7, %rax
    jl      .Lscalar_B
    
.Lvector_B:
    vmovupd -8(%r10,%rsi,8), %ymm0   # A[i-1 .. i+6]
    vmovupd (%r10,%rsi,8), %ymm1     # A[i .. i+7]
    vmovupd 8(%r10,%rsi,8), %ymm2    # A[i+1 .. i+8]
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    
    vmovupd %ymm3, (%r11,%rsi,8)
    
    addq    $8, %rsi
    cmpq    %r12, %rsi
    jle     .Lvector_B
    
.Lscalar_B:
    cmpq    %r9, %rsi
    jg      .Lphase1_done
    
.Lscalar_B_loop:
    movsd   -8(%r10,%rsi,8), %xmm0   # A[i-1]
    addsd   (%r10,%rsi,8), %xmm0     # + A[i]
    addsd   8(%r10,%rsi,8), %xmm0    # + A[i+1]
    mulsd   %xmm14, %xmm0            # /3
    movsd   %xmm0, (%r11,%rsi,8)     # B[i] = ...
    
    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lscalar_B_loop
    
.Lphase1_done:
    
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1])/3 for i=1..n-2
    movq    %rdx, %r10          # A dest (original)
    movq    %rcx, %r11          # B source (original)
    
    # Swap: use rdx as dest (A), rcx as source (B)
    # Already have A in rdx, B in rcx
    movq    $1, %rsi            # i = 1
    
    # Vector phase
    cmpq    $7, %rax
    jl      .Lscalar_A
    
.Lvector_A:
    vmovupd -8(%rcx,%rsi,8), %ymm0   # B[i-1 .. i+6]
    vmovupd (%rcx,%rsi,8), %ymm1     # B[i .. i+7]
    vmovupd 8(%rcx,%rsi,8), %ymm2    # B[i+1 .. i+8]
    
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    
    vmovupd %ymm3, (%rdx,%rsi,8)
    
    addq    $8, %rsi
    cmpq    %r12, %rsi
    jle     .Lvector_A
    
.Lscalar_A:
    cmpq    %r9, %rsi
    jg      .Lphase2_done
    
.Lscalar_A_loop:
    movsd   -8(%rcx,%rsi,8), %xmm0   # B[i-1]
    addsd   (%rcx,%rsi,8), %xmm0     # + B[i]
    addsd   8(%rcx,%rsi,8), %xmm0    # + B[i+1]
    mulsd   %xmm14, %xmm0            # /3
    movsd   %xmm0, (%rdx,%rsi,8)     # A[i] = ...
    
    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lscalar_A_loop
    
.Lphase2_done:
    
    decq    %r8
    jnz     .Ltstep_loop
    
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
.Lone_third:
    .double 0.33333333333333333333
    .size jacobi1d, .-jacobi1d
