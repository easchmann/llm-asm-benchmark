# jacobi2d - 2D Jacobi iteration
# Arguments (System V AMD64):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    movq    %rsp, %rbp
    subq    $8, %rsp          # 16-byte alignment

    movq    %rdi, %r11        # tsteps
    movq    %rsi, %r10        # n
    movq    %rdx, %rbx        # A
    movq    %rcx, %r12        # B

    # n-1 stored in r9 (upper bound for i, exclusive)
    leaq    -1(%r10), %r9     # r9 = n - 1

    # Load 0.2 as a double into xmm7
    movsd   LC0(%rip), %xmm7

.Ltstep_loop:
    # --- Phase 1: B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j]) ---
    movq    $1, %r8           # i = 1
.Lb_outer:
    cmpq    %r9, %r8
    jae     .Lb_done
    # r14 = i * n
    imulq   %r10, %r8, %r14

    movq    $1, %r13          # j = 1
.Lb_inner:
    cmpq    %r9, %r13
    jae     .Lb_next_i

    # rax = i*n + j
    leaq    (%r14, %r13), %rax

    # Center: A[rax]
    movsd   (%rbx, %rax, 8), %xmm0
    # Left: A[rax - 1]
    movsd   -8(%rbx, %rax, 8), %xmm1
    # Right: A[rax + 1]
    movsd   8(%rbx, %rax, 8), %xmm2
    # Down: A[rax + n]
    leaq    (%rax, %r10), %r15
    movsd   (%rbx, %r15, 8), %xmm3
    # Up: A[rax - n]
    subq    %r10, %r15
    movsd   (%rbx, %r15, 8), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    # Multiply by 0.2
    mulsd   %xmm7, %xmm0
    # Store to B[rax]
    movsd   %xmm0, (%r12, %rax, 8)

    incq    %r13
    jmp     .Lb_inner
.Lb_next_i:
    incq    %r8
    jmp     .Lb_outer
.Lb_done:

    # --- Phase 2: A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j]) ---
    movq    $1, %r8           # i = 1
.La_outer:
    cmpq    %r9, %r8
    jae     .La_done
    # r14 = i * n
    imulq   %r10, %r8, %r14

    movq    $1, %r13          # j = 1
.La_inner:
    cmpq    %r9, %r13
    jae     .La_next_i

    # rax = i*n + j
    leaq    (%r14, %r13), %rax

    # Center: B[rax]
    movsd   (%r12, %rax, 8), %xmm0
    # Left: B[rax - 1]
    movsd   -8(%r12, %rax, 8), %xmm1
    # Right: B[rax + 1]
    movsd   8(%r12, %rax, 8), %xmm2
    # Down: B[rax + n]
    leaq    (%rax, %r10), %r15
    movsd   (%r12, %r15, 8), %xmm3
    # Up: B[rax - n]
    subq    %r10, %r15
    movsd   (%r12, %r15, 8), %xmm4

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    # Multiply by 0.2
    mulsd   %xmm7, %xmm0
    # Store to A[rax]
    movsd   %xmm0, (%rbx, %rax, 8)

    incq    %r13
    jmp     .La_inner
.La_next_i:
    incq    %r8
    jmp     .La_outer
.La_done:

    # decrement tsteps
    decq    %r11
    testq   %r11, %r11
    jne     .Ltstep_loop

    # epilogue
    addq    $8, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .align 8
LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
