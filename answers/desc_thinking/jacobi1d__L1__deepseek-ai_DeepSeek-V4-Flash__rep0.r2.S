    .text
    .globl jacobi1d
    .type jacobi1d, @function

# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

# Register usage:
#   r12 = tsteps
#   r13 = n
#   r14 = A
#   r15 = B
#   rax  = loop index
#   rbx  = n-2 (last valid index)
#   xmm0-5 / ymm0-5 for computations

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp                  # align stack to 16 bytes

    movq    %rdi, %r12                # tsteps
    movq    %rsi, %r13                # n
    movq    %rdx, %r14                # A
    movq    %rcx, %r15                # B

    # Loop over tsteps
.Ltstep_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i = 1 .. n-2
    movq    $1, %rax                  # i = 1
    movq    %r13, %rbx
    subq    $2, %rbx                  # rbx = n-2 (last valid i)

    cmpq    %rbx, %rax
    jg      .Lb_done

    .align 16
.Lb_loop:
    movsd   -8(%r14,%rax,8), %xmm0    # A[i-1]
    movsd   (%r14,%rax,8), %xmm1      # A[i]
    movsd   8(%r14,%rax,8), %xmm2     # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .Lb_loop

.Lb_done:

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1 .. n-2
    movq    $1, %rax
    movq    %r13, %rbx
    subq    $2, %rbx

    cmpq    %rbx, %rax
    jg      .La_done

    .align 16
.La_loop:
    movsd   -8(%r15,%rax,8), %xmm0    # B[i-1]
    movsd   (%r15,%rax,8), %xmm1      # B[i]
    movsd   8(%r15,%rax,8), %xmm2     # B[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .La_loop

.La_done:

    decq    %r12
    jnz     .Ltstep_loop

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
