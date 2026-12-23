    .text
    .globl jacobi1d
    .type jacobi1d, @function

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

    # n - 2 = number of interior points (i from 1 to n-2 inclusive)
    leaq    -2(%rsi), %r8       # r8 = n-2 (count of interior elements)
    leaq    1(%rdx), %r9        # r9 = A + 1 (start of interior for A)
    leaq    1(%rcx), %r10       # r10 = B + 1 (start of interior for B)

    # Special case: if n-2 < 8, handle scalar (less than one vector)
    cmpq    $8, %r8
    jl      .Lscalar_loop

    # Main vectorized loop over tsteps
    movq    %rdi, %r11          # r11 = tsteps (outer loop counter)

.Ltstep_loop:
    # Step 1: B_i = (A_{i-1} + A_i + A_{i+1}) / 3 for i=1..n-2
    xorl    %eax, %eax          # i = 0 (indices into interior arrays)
    movq    %r8, %r12           # r12 = remaining count = n-2

    # Load first two A values for the initial offset
    vmovupd (%r9), %ymm0        # ymm0 = A[1..8] (since r9 = A+1)
    vmovupd -8(%r9), %ymm1      # ymm1 = A[0..7] (previous)
    vmovupd 8(%r9), %ymm2       # ymm2 = A[2..9] (next)

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r10)       # store B[1..8]

    # Loop for remaining vector chunks (8-wide)
    addq    $8, %r9
    addq    $8, %r10
    subq    $8, %r12

    cmpq    $8, %r12
    jl      .Lhandle_remainder_b

.Lvector_b_loop:
    # Shift: load next A values (A[i], A[i+1], A[i-1])
    vmovupd (%r9), %ymm0        # current
    vmovupd -8(%r9), %ymm1      # previous
    vmovupd 8(%r9), %ymm2       # next

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r10)

    addq    $8, %r9
    addq    $8, %r10
    subq    $8, %r12
    cmpq    $8, %r12
    jge     .Lvector_b_loop

.Lhandle_remainder_b:
    # Handle remaining elements (0..7)
    testq   %r12, %r12
    je      .Lstep2
    # scalar remainder for B
    xorl    %eax, %eax
.Lscalar_b_rem:
    movsd   -8(%r9,%rax,8), %xmm0   # A[i-1]
    addsd   (%r9,%rax,8), %xmm0     # + A[i]
    addsd   8(%r9,%rax,8), %xmm0    # + A[i+1]
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r10,%rax,8)    # B[i]
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar_b_rem

.Lstep2:
    # Step 2: A_i = (B_{i-1} + B_i + B_{i+1}) / 3 for i=1..n-2
    # Reset pointers back to start of interior
    movq    1(%rdx), %r9        # A+1 (note: rdx is A, still)
    
    # reset B pointer to start of interior (B+1) – but we stored in B above, so we can read from there
    # The stored B values start at (rcx+1). We can use r10 which points to B+1+... after last store, but simpler: 
    leaq    1(%rcx), %r10

    xorl    %eax, %eax
    movq    %r8, %r12

    # Load first two B values
    vmovupd (%r10), %ymm0       # B[1..8]
    vmovupd -8(%r10), %ymm1     # B[0..7]
    vmovupd 8(%r10), %ymm2      # B[2..9]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r9)        # store A[1..8]

    addq    $8, %r9
    addq    $8, %r10
    subq    $8, %r12

    cmpq    $8, %r12
    jl      .Lhandle_remainder_a

.Lvector_a_loop:
    vmovupd (%r10), %ymm0
    vmovupd -8(%r10), %ymm1
    vmovupd 8(%r10), %ymm2

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm3
    vmovupd %ymm3, (%r9)

    addq    $8, %r9
    addq    $8, %r10
    subq    $8, %r12
    cmpq    $8, %r12
    jge     .Lvector_a_loop

.Lhandle_remainder_a:
    # Handle remaining elements for A
    testq   %r12, %r12
    je      .Lnext_tstep
    xorl    %eax, %eax
.Lscalar_a_rem:
    movsd   -8(%r10,%rax,8), %xmm0   # B[i-1]
    addsd   (%r10,%rax,8), %xmm0     # + B[i]
    addsd   8(%r10,%rax,8), %xmm0    # + B[i+1]
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r9,%rax,8)      # A[i]
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lscalar_a_rem

.Lnext_tstep:
    decq    %r11
    jnz     .Ltstep_loop

    jmp     .Ldone

.Lscalar_loop:
    # Scalar version for small n
    movq    %rdi, %r11
.Lscalar_tloop:
    xorl    %eax, %eax
.Lscalar_b_loop:
    movsd   -8(%r9,%rax,8), %xmm0
    addsd   (%r9,%rax,8), %xmm0
    addsd   8(%r9,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lscalar_b_loop

    # now A update from B
    leaq    1(%rcx), %r10       # reset B pointer
    leaq    1(%rdx), %r9        # reset A pointer
    xorl    %eax, %eax
.Lscalar_a_loop:
    movsd   -8(%r10,%rax,8), %xmm0
    addsd   (%r10,%rax,8), %xmm0
    addsd   8(%r10,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rax
    cmpq    %r8, %rax
    jl      .Lscalar_a_loop

    decq    %r11
    jnz     .Lscalar_tloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333333333
    .size jacobi1d, .-jacobi1d
