/* x86-64 Linux, System V calling convention
 * void heat3d(long tsteps, long n, double *A, double *B)
 */

    .text
    .globl heat3d
    .p2align 4
    .type heat3d, @function

    # Data for 0.125 as a double
    .data
.Ldbl_0_125:
    .quad 0x3FC0000000000000

    .text
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r15   # tsteps
    movq    %rsi, %r12   # n
    movq    %rdx, %r13   # A
    movq    %rcx, %r14   # B

    # Precompute n^2
    movq    %r12, %rax
    imulq   %r12, %rax
    movq    %rax, %r11   # r11 = n^2

    # L = n - 2 (number of interior elements in each dimension)
    leaq    -2(%r12), %r10  # r10 = L

    # Load constant 0.125
    movsd   .Ldbl_0_125, %xmm7

    # Outer time loop
    movq    $0, %rax
.L_time_loop:
    cmpq    %r15, %rax
    jge     .L_time_done

    # ============ Block 1: B = f(A) ============
    movq    $1, %rbx          # i = 1
.L_i_loop1:
    cmpq    %r10, %rbx
    jg      .L_i_done1

    # j loop
    movq    $1, %rcx
.L_j_loop1:
    cmpq    %r10, %rcx
    jg      .L_j_done1

    # base_ij = i * n^2 + j * n
    movq    %r11, %r8
    imulq   %rbx, %r8         # r8 = i * n^2
    movq    %r12, %r9
    imulq   %rcx, %r9         # r9 = j * n
    addq    %r9, %r8          # r8 = base_ij (element index)

    # k loop
    movq    $1, %r9
.L_k_loop1:
    cmpq    %r10, %r9
    jg      .L_k_done1

    # Compute address offsets
    # center: base_ij + k
    leaq    (%r8, %r9), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm0     # center

    # im1: base_ij - n^2 + k
    leaq    -(%r11, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm1     # im1

    # ip1: base_ij + n^2 + k
    leaq    (%r11, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm2     # ip1

    # jm1: base_ij - n + k
    leaq    -(%r12, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm3     # jm1

    # jp1: base_ij + n + k
    leaq    (%r12, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm4     # jp1

    # km1: base_ij + k - 1
    leaq    -1(%r8, %r9), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm5     # km1

    # kp1: base_ij + k + 1
    leaq    1(%r8, %r9), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm6     # kp1

    # Compute term_i = ip1 - 2*center + im1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1      # xmm1 = 2*center
    subsd   %xmm1, %xmm2      # xmm2 = ip1 - 2*center
    addsd   %xmm1, %xmm2      # Wait, we need to add im1, but xmm1 is 2*center now
    # Let me reorganize to avoid overwriting issues
    # Reload im1
    leaq    -(%r11, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm1     # im1
    addsd   %xmm1, %xmm2      # xmm2 = term_i

    # Compute term_j = jp1 - 2*center + jm1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1      # xmm1 = 2*center
    subsd   %xmm1, %xmm4      # xmm4 = jp1 - 2*center
    leaq    -(%r12, %r8, %r9, 1), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   (%r10), %xmm1     # jm1
    addsd   %xmm1, %xmm4      # xmm4 = term_j

    # Compute term_k = kp1 - 2*center + km1
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1      # xmm1 = 2*center
    subsd   %xmm1, %xmm6      # xmm6 = kp1 - 2*center
    addsd   %xmm5, %xmm6      # xmm6 = term_k (xmm5 is still km1)

    # Sum = term_i + term_j + term_k
    addsd   %xmm4, %xmm2      # xmm2 = term_i + term_j
    addsd   %xmm6, %xmm2      # xmm2 = sum

    # Result = 0.125 * sum + center
    mulsd   %xmm7, %xmm2      # xmm2 = 0.125 * sum
    addsd   %xmm0, %xmm2      # xmm2 = result

    # Store to B
    leaq    (%r8, %r9), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   %xmm2, (%r10)

    incq    %r9
    jmp     .L_k_loop1

.L_k_done1:
    incq    %rcx
    jmp     .L_j_loop1
.L_j_done1:
    incq    %rbx
    jmp     .L_i_loop1
.L_i_done1:

    # ============ Block 2: A = f(B) ============
    movq    $1, %rbx
.L_i_loop2:
    cmpq    %r10, %rbx
    jg      .L_i_done2

    movq    $1, %rcx
.L_j_loop2:
    cmpq    %r10, %rcx
    jg      .L_j_done2

    # base_ij = i * n^2 + j * n
    movq    %r11, %r8
    imulq   %rbx, %r8
    movq    %r12, %r9
    imulq   %rcx, %r9
    addq    %r9, %r8

    movq    $1, %r9
.L_k_loop2:
    cmpq    %r10, %r9
    jg      .L_k_done2

    # Load from B
    leaq    (%r8, %r9), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm0     # center

    leaq    -(%r11, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm1     # im1

    leaq    (%r11, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm2     # ip1

    leaq    -(%r12, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm3     # jm1

    leaq    (%r12, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm4     # jp1

    leaq    -1(%r8, %r9), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm5     # km1

    leaq    1(%r8, %r9), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm6     # kp1

    # Compute term_i
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm2
    leaq    -(%r11, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm1, %xmm2

    # Compute term_j
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm4
    leaq    -(%r12, %r8, %r9, 1), %rdx
    leaq    (%r14, %rdx, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm1, %xmm4

    # Compute term_k
    movsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm6
    addsd   %xmm5, %xmm6

    # Sum
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2

    # Result
    mulsd   %xmm7, %xmm2
    addsd   %xmm0, %xmm2

    # Store to A
    leaq    (%r8, %r9), %rdx
    leaq    (%r13, %rdx, 8), %r10
    movsd   %xmm2, (%r10)

    incq    %r9
    jmp     .L_k_loop2

.L_k_done2:
    incq    %rcx
    jmp     .L_j_loop2
.L_j_done2:
    incq    %rbx
    jmp     .L_i_loop2
.L_i_done2:

    incq    %rax
    jmp     .L_time_loop

.L_time_done:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

    .size heat3d, .-heat3d
