# atax.S - x86-64 assembly implementation
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 ABI calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register allocation:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # rbp = tmp
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %rbp

    # Step 1: Zero out y[0..n-1]
    pxor    %xmm0, %xmm0
    movq    %r13, %rcx          # loop counter
zero_loop:
    movapd  %xmm0, (%rbx,%rcx,8)
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      zero_loop

    # Step 2: Outer loop over rows i = 0..m-1
    movq    $0, %rax            # i = 0
row_loop:
    # Compute row_base = A + i * n * 8
    movq    %rax, %r11          # r11 = i
    movq    %r13, %r10
    imulq   %r11, %r10          # r10 = i * n
    leaq    (%r14, %r10, 8), %r10   # r10 = A + i*n*8 = start of row i

    # Step 2a: Compute tmp[i] = dot product of row i and x
    pxor    %xmm1, %xmm1        # xmm1 = 0.0 (accumulator)
    movq    $0, %rcx            # j = 0
dot_loop:
    movsd   (%r10, %rcx, 8), %xmm2
    movsd   (%r15, %rcx, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      dot_loop

    # Store tmp[i] = xmm1
    movsd   %xmm1, (%rbp, %r11, 8)

    # Step 2b: For each column j, y[j] += A[i][j] * tmp[i]
    # tmp[i] is in xmm1
    movq    $0, %rcx
update_loop:
    movsd   (%r10, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    # Load y[j], add, store back
    movsd   (%rbx, %rcx, 8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      update_loop

    # Next row
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      row_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
