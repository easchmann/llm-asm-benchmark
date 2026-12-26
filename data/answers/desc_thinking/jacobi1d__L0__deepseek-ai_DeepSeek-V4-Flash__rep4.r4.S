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

    # Precompute: 1/3.0
    movsd   .Lone_third(%rip), %xmm15   # scalar 1/3

    # Loop counter for t
    xorl    %r11d, %r11d        # t = 0

.Ltloop:
    cmpq    %r12, %r11
    jge     .Ldone

    # First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2
    # Using scalar loop for correctness
    movq    $1, %r10            # i = 1
.Lloop_B:
    cmpq    %r13, %r10
    jge     .Lend_B             # while i < n-1

    # Load A[i-1], A[i], A[i+1]
    leaq    (%r14,%r10,8), %rax    # &A[i]
    movsd   -8(%rax), %xmm0        # A[i-1]
    addsd   (%rax), %xmm0          # +A[i]
    addsd   8(%rax), %xmm0         # +A[i+1]
    mulsd   %xmm15, %xmm0          # * (1/3)
    
    leaq    (%r15,%r10,8), %rcx    # &B[i]
    movsd   %xmm0, (%rcx)          # B[i] = result
    
    incq    %r10
    jmp     .Lloop_B

.Lend_B:
    # Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2
    movq    $1, %r10            # i = 1
.Lloop_A:
    cmpq    %r13, %r10
    jge     .Lend_A

    # Load B[i-1], B[i], B[i+1]
    leaq    (%r15,%r10,8), %rax    # &B[i]
    movsd   -8(%rax), %xmm0        # B[i-1]
    addsd   (%rax), %xmm0          # +B[i]
    addsd   8(%rax), %xmm0         # +B[i+1]
    mulsd   %xmm15, %xmm0          # * (1/3)
    
    leaq    (%r14,%r10,8), %rcx    # &A[i]
    movsd   %xmm0, (%rcx)          # A[i] = result
    
    incq    %r10
    jmp     .Lloop_A

.Lend_A:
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

.Lfunc_end:
    .size jacobi1d, .Lfunc_end - jacobi1d

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333
