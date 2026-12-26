# jacobi1d implementation in x86-64 AT&T syntax
    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbp
    movq    %rsp, %rbp
    
    # Save callee-saved registers (if any)
    # We'll use r8-r11 for loop counters and pointers
    
    # Check boundaries: we need n >= 3 (guaranteed)
    
    # Loop over tsteps
    movq    %rdi, %r8          # r8 = tsteps loop counter
    testq   %r8, %r8
    jle     .Ldone             # if tsteps <= 0, exit
    
    # Set up constants
    vbroadcastsd .Lthree(%rip), %ymm15   # ymm15 = 3.0 (for division)
    # Reciprocal of 3 for multiplication
    vbroadcastsd .Lone_third(%rip), %ymm14 # ymm14 = 1/3
    
    # Compute vectorizable region: from i=1 to n-2 inclusive
    # That's (n-2) elements total, with boundary elements excluded
    # We'll handle the middle in chunks of 8 doubles, with scalar tail
    
    leaq    -2(%rsi), %rax     # rax = n-2 (number of interior points)
    movq    %rax, %r9          # r9 = n-2
    
    # Main loop over tsteps
.Ltstep_loop:
    # Phase 1: B_i = (A_{i-1} + A_i + A_{i+1})/3  for i=1..n-2
    
    # We'll process 8 elements at a time.
    # For a contiguous block of 8 interior indices i..i+7,
    # we need A[i-1 .. i+8] (i.e., 10 elements)
    
    movq    %rdx, %r10         # A pointer
    movq    %rcx, %r11         # B pointer
    
    # Skip first interior element (i=1) for vectorization start at i=1
    # We'll handle scalar edges and vector core
    
    movq    $1, %rsi           # current index i = 1 (scalar)
    
    # Vector loop: while i <= n-2-8+1? Actually while i+8 <= n-1 (i <= n-9)
    leaq    -8(%rax), %r12     # r12 = n-10 (max start index for vector)
    cmpq    $7, %rax           # if n-2 >= 8, we have vector work
    jl      .Lscalar_B         # if too small, go scalar
    
    # Vector loop for B
.Lvector_B:
    # Process 8 interior points: indices i..i+7
    # Load A[i-1..i+8] (10 consecutive doubles)
    # We'll use unaligned loads
    
    vmovupd -8(%r10,%rsi,8), %ymm0   # A[i-1 .. i+6] (8 values) - premature, need careful
    # Actually better: load A[i-1], A[i], A[i+1] properly
    
    # Load A[i-1], A[i], A[i+1] for 8 points:
    # Step 1: load A[i-1 .. i+6] into ymm0
    vmovupd -8(%r10,%rsi,8), %ymm0   # ymm0 = A[i-1], A[i], ..., A[i+6]
    # Step 2: load A[i .. i+7] into ymm1
    vmovupd (%r10,%rsi,8), %ymm1     # ymm1 = A[i], ..., A[i+7]
    # Step 3: load A[i+1 .. i+8] into ymm2
    vmovupd 8(%r10,%rsi,8), %ymm2    # ymm2 = A[i+1], ..., A[i+8]
    
    # Now compute B = (A[i-1]+A[i]+A[i+1])/3
    vaddpd  %ymm0, %ymm1, %ymm3      # ymm3 = A[i-1]+A[i]
    vaddpd  %ymm3, %ymm2, %ymm3      # ymm3 = A[i-1]+A[i]+A[i+1]
    vmulpd  %ymm14, %ymm3, %ymm3     # ymm3 = sum/3
    
    # Store to B[i..i+7]
    vmovupd %ymm3, (%r11,%rsi,8)
    
    addq    $8, %rsi                 # i += 8
    cmpq    %r12, %rsi               # compare with max start (i <= n-10)
    jle     .Lvector_B
    
.Lscalar_B:
    # Scalar tail for B
    cmpq    %r9, %rsi                # while i <= n-2
    jg      .Lphase1_done
    
.Lscalar_B_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   -8(%r10,%rsi,8), %xmm0   # A[i-1]
    addsd   (%r10,%rsi,8), %xmm0     # + A[i]
    addsd   8(%r10,%rsi,8), %xmm0    # + A[i+1]
    mulsd   %xmm14, %xmm0            # /3
    movsd   %xmm0, (%r11,%rsi,8)     # B[i] = ...
    
    incq    %rsi
    cmpq    %r9, %rsi
    jle     .Lscalar_B_loop
    
.Lphase1_done:
    
    # Phase 2: A_i = (B_{i-1} + B_i + B_{i+1})/3 for i=1..n-2
    # Now A is destination, B is source
    # We'll swap roles: use rdx as destination, rcx as source
    # But need to save original pointers
    movq    %rdx, %r10         # original A
    movq    %rcx, %r11         # original B
    
    # We'll use rdx as dest (A), rcx as src (B)
    movq    %r10, %rdx         # A as dest
    movq    %r11, %rcx         # B as source
    
    # Now compute A[i] = (B[i-1] + B[i] + B[i+1])/3
    movq    $1, %rsi           # i = 1
    
    # Vector loop similar, but now source is B (rcx), dest is A (rdx)
    leaq    -8(%rax), %r12     # r12 = n-10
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
    
    # Decrement tsteps counter
    decq    %r8
    jnz     .Ltstep_loop
    
.Ldone:
    popq    %rbp
    ret
    
    .section .rodata
.align 32
.Lthree:
    .double 3.0
.Lone_third:
    .double 0.33333333333333333333
    .size jacobi1d, .-jacobi1d
