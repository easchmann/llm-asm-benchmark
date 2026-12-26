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

    # Save arguments
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # n-1 in rbx for loop bound comparison
    leaq    -1(%r13), %rbx      # n-1

    # If n-2 <= 0, nothing to do (but n >= 3 guaranteed, so skip check)

    # Compute vector count: n-2 elements per inner loop, do 4 at a time (AVX2)
    # We'll handle remainder with scalar code.

    # Precompute: 1/3.0
    movsd   .Lone_third(%rip), %xmm15   # scalar 1/3

    # Alias pointers: inner start at index 1, so pA+8, pB+8
    leaq    8(%r14), %rax        # A+1
    leaq    8(%r15), %rcx        # B+1

    # Loop counter for main t loop
    xorl    %r11d, %r11d         # t = 0

.Ltloop:
    cmpq    %r12, %r11
    jge     .Ldone

    # First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2
    # Vectorized for 4 doubles at a time using AVX2
    movq    %r13, %rdx
    subq    $2, %rdx             # count = n-2
    xorl    %r10d, %r10d         # i = 0 (relative index)
    movq    %rax, %r8            # current A+1+i
    movq    %rcx, %r9            # current B+1+i

.Lvector_loop_B:
    cmpq    %rdx, %r10
    jge     .Ltail_B

    # Load A[i-1], A[i], A[i+1] for 4 elements
    vmovupd -8(%r8), %ymm0       # A[i-1] .. A[i+2]
    vmovupd (%r8), %ymm1         # A[i] .. A[i+3]
    vmovupd 8(%r8), %ymm2        # A[i+1] .. A[i+4]

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3 # multiply by 1/3
    vmovupd %ymm3, (%r9)         # store to B[i]..B[i+3]

    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %r10
    jmp     .Lvector_loop_B

.Ltail_B:
    # Scalar remainder for B
.Lscalar_B:
    cmpq    %rdx, %r10
    jge     .Lstart_second_loop

    movsd   -8(%r8), %xmm0       # A[i-1]
    addsd   (%r8), %xmm0         # +A[i]
    addsd   8(%r8), %xmm0        # +A[i+1]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)

    incq    %r10
    addq    $8, %r8
    addq    $8, %r9
    jmp     .Lscalar_B

.Lstart_second_loop:
    # Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3
    movq    %r13, %rdx
    subq    $2, %rdx
    xorl    %r10d, %r10d
    movq    %rcx, %r8            # current B+1+i
    movq    %rax, %r9            # current A+1+i

.Lvector_loop_A:
    cmpq    %rdx, %r10
    jge     .Ltail_A

    vmovupd -8(%r8), %ymm0
    vmovupd (%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %r10
    jmp     .Lvector_loop_A

.Ltail_A:
.Lscalar_A:
    cmpq    %rdx, %r10
    jge     .Lend_inner_A

    movsd   -8(%r8), %xmm0
    addsd   (%r8), %xmm0
    addsd   8(%r8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)

    incq    %r10
    addq    $8, %r8
    addq    $8, %r9
    jmp     .Lscalar_A

.Lend_inner_A:
    incq    %r11
    jmp     .Ltloop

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
    .double 0.3333333333333333

.size jacobi1d, .-jacobi1d
