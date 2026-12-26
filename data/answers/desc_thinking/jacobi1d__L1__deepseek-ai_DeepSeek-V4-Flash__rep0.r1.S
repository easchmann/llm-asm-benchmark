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

    # Vectorized loop, 4 doubles at a time using SSE2 for safety
    # (AVX2 would also work, but SSE2 is always available and simpler)
    cmpq    $8, %rbx
    jl      .Lb_scalar_loop           # if n-2 < 8, scalar

    .align 16
.Lb_vec_loop:
    # Process 4 elements at once: i, i+1, i+2, i+3
    movsd   -8(%r14,%rax,8), %xmm0    # A[i-1]
    movsd   (%r14,%rax,8), %xmm1      # A[i]
    movsd   8(%r14,%rax,8), %xmm2     # A[i+1]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)

    movsd   (%r14,%rax,8), %xmm0      # A[i]
    movsd   8(%r14,%rax,8), %xmm1     # A[i+1]
    movsd   16(%r14,%rax,8), %xmm2    # A[i+2]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 8(%r15,%rax,8)

    movsd   8(%r14,%rax,8), %xmm0     # A[i+1]
    movsd   16(%r14,%rax,8), %xmm1    # A[i+2]
    movsd   24(%r14,%rax,8), %xmm2    # A[i+3]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 16(%r15,%rax,8)

    movsd   16(%r14,%rax,8), %xmm0    # A[i+2]
    movsd   24(%r14,%rax,8), %xmm1    # A[i+3]
    movsd   32(%r14,%rax,8), %xmm2    # A[i+4]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 24(%r15,%rax,8)

    addq    $4, %rax
    cmpq    %rbx, %rax
    jle     .Lb_vec_loop              # continue if i <= n-2

    # If we went past n-2, back up by 1 and handle final element(s)
    cmpq    %rbx, %rax
    jg      .Lb_done
    # Actually, careful: after the loop, rax > rbx. If rax == rbx+1, we did all.
    # If we overshot, adjust:
    movq    %rbx, %rax
    subq    $3, %rax
    jle     .Lb_done
.Lb_last:
    movsd   -8(%r14,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    addsd   8(%r14,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .Lb_last
    jmp     .Lb_done

.Lb_scalar_loop:
    cmpq    %rbx, %rax
    jg      .Lb_done
.Lb_scalar_one:
    movsd   -8(%r14,%rax,8), %xmm0
    addsd   (%r14,%rax,8), %xmm0
    addsd   8(%r14,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .Lb_scalar_one

.Lb_done:

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1 .. n-2
    movq    $1, %rax
    movq    %r13, %rbx
    subq    $2, %rbx

    cmpq    $8, %rbx
    jl      .La_scalar_loop

    .align 16
.La_vec_loop:
    # Process 4 elements at once
    movsd   -8(%r15,%rax,8), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    movsd   8(%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)

    movsd   (%r15,%rax,8), %xmm0
    movsd   8(%r15,%rax,8), %xmm1
    movsd   16(%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 8(%r14,%rax,8)

    movsd   8(%r15,%rax,8), %xmm0
    movsd   16(%r15,%rax,8), %xmm1
    movsd   24(%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 16(%r14,%rax,8)

    movsd   16(%r15,%rax,8), %xmm0
    movsd   24(%r15,%rax,8), %xmm1
    movsd   32(%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, 24(%r14,%rax,8)

    addq    $4, %rax
    cmpq    %rbx, %rax
    jle     .La_vec_loop

    movq    %rbx, %rax
    subq    $3, %rax
    jle     .La_done
.La_last:
    movsd   -8(%r15,%rax,8), %xmm0
    addsd   (%r15,%rax,8), %xmm0
    addsd   8(%r15,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .La_last
    jmp     .La_done

.La_scalar_loop:
    cmpq    %rbx, %rax
    jg      .La_done
.La_scalar_one:
    movsd   -8(%r15,%rax,8), %xmm0
    addsd   (%r15,%rax,8), %xmm0
    addsd   8(%r15,%rax,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jle     .La_scalar_one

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

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
