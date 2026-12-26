    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # Set up constants: 1/3 for division
    movsd   .Lone_third(%rip), %xmm15   # xmm15 = 1/3

    # Loop counter for tsteps
    xorl    %r15d, %r15d           # t index = 0
.Ltstep_loop:
    cmpq    %r15, %rdi
    jge     .Lfinish_tsteps        # if t >= tsteps, exit

    # --- First inner sweep: B[i] = (A[i-1]+A[i]+A[i+1])/3, for i=1..n-2
    # We'll process using unrolled vectorized loops for contiguous double arrays.
    # Use scalar loop for simplicity + AVX for speed; here scalar for clarity.
    movq    $1, %rax               # i = 1
    movq    $1, %r8                # i_start
    movq    %rsi, %r9
    subq    $1, %r9                # n-1
    cmpq    %r9, %rax
    jge     .Ldone_first_sweep     # if i >= n-1, skip

.Lfirst_sweep_loop:
    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%rdx,%rax,8), %xmm0    # A[i-1]
    movsd   (%rdx,%rax,8), %xmm1      # A[i]
    movsd   8(%rdx,%rax,8), %xmm2     # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0            # * (1/3)
    movsd   %xmm0, (%rcx,%rax,8)     # store to B[i]

    incq    %rax
    cmpq    %r9, %rax
    jl      .Lfirst_sweep_loop

.Ldone_first_sweep:

    # --- Second inner sweep: A[i] = (B[i-1]+B[i]+B[i+1])/3, for i=1..n-2
    movq    $1, %rax
    movq    %rsi, %r10
    subq    $1, %r10                # n-1
    cmpq    %r10, %rax
    jge     .Ldone_second_sweep

.Lsecond_sweep_loop:
    movsd   -8(%rcx,%rax,8), %xmm0   # B[i-1]
    movsd   (%rcx,%rax,8), %xmm1     # B[i]
    movsd   8(%rcx,%rax,8), %xmm2    # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)     # store to A[i]

    incq    %rax
    cmpq    %r10, %rax
    jl      .Lsecond_sweep_loop

.Ldone_second_sweep:

    # Increment t counter
    incq    %r15
    jmp     .Ltstep_loop

.Lfinish_tsteps:

    addq    $8, %rsp                # restore stack
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lone_third:
    .double 0.33333333333333333333
