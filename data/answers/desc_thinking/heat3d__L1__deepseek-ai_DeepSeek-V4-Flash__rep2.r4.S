    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movq    %rdi, -24(%rbp)    # tsteps
    movq    %rsi, -16(%rbp)    # n
    movq    %rdx, %r13         # A
    movq    %rcx, %r14         # B

    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -8(%rbp)     # n-2

    movsd   .Lconst_0_125(%rip), %xmm15

timestep_loop:
    movq    -24(%rbp), %rax
    testq   %rax, %rax
    jz      done

    # --- first half: B from A ---
    movq    $1, %r8
i_loop_AB:
    cmpq    -8(%rbp), %r8
    jg      finish_AB

    movq    $1, %r9
j_loop_AB:
    cmpq    -8(%rbp), %r9
    jg      next_i_AB

    # compute base offset for (i,j,1) in elements
    movq    %r8, %rax
    imulq   -16(%rbp), %rax    # i * n
    addq    %r9, %rax          # i*n + j
    imulq   -16(%rbp), %rax    # (i*n + j) * n
    addq    $1, %rax           # + 1 (start at k=1)
    leaq    (%r13,%rax,8), %r10   # &A[i][j][1]
    leaq    (%r14,%rax,8), %r11   # &B[i][j][1]

    movq    $1, %r12
k_loop_AB:
    cmpq    -8(%rbp), %r12
    jg      next_j_AB

    movsd   (%r10), %xmm0        # A[i][j][k]

    # i+1 and i-1 neighbors
    movq    -16(%rbp), %rax
    imulq   -16(%rbp), %rax      # n*n
    movsd   (%r10,%rax,8), %xmm1 # A[i+1][j][k]
    movsd   -8(%r10,%rax,8), %xmm2  # A[i-1][j][k] (offset by n*n*8)

    addsd   %xmm2, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm15, %xmm1

    # j+1 and j-1 neighbors
    movq    -16(%rbp), %rax
    movsd   (%r10,%rax,8), %xmm2 # A[i][j+1][k]
    movsd   -8(%r10,%rax,8), %xmm3 # A[i][j-1][k] (offset by n*8)

    addsd   %xmm3, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm15, %xmm2

    # k+1 and k-1 neighbors
    movsd   8(%r10), %xmm3       # A[i][j][k+1]
    movsd   -8(%r10), %xmm4      # A[i][j][k-1]

    addsd   %xmm4, %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    mulsd   %xmm15, %xmm3

    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    incq    %r12
    jmp     k_loop_AB

next_j_AB:
    incq    %r9
    jmp     j_loop_AB

next_i_AB:
    incq    %r8
    jmp     i_loop_AB

finish_AB:

    # --- second half: A from B ---
    movq    $1, %r8
i_loop_BA:
    cmpq    -8(%rbp), %r8
    jg      finish_BA

    movq    $1, %r9
j_loop_BA:
    cmpq    -8(%rbp), %r9
    jg      next_i_BA

    # compute base offset for (i,j,1) in elements
    movq    %r8, %rax
    imulq   -16(%rbp), %rax    # i * n
    addq    %r9, %rax          # i*n + j
    imulq   -16(%rbp), %rax    # (i*n + j) * n
    addq    $1, %rax           # + 1
    leaq    (%r14,%rax,8), %r10   # &B[i][j][1]
    leaq    (%r13,%rax,8), %r11   # &A[i][j][1]

    movq    $1, %r12
k_loop_BA:
    cmpq    -8(%rbp), %r12
    jg      next_j_BA

    movsd   (%r10), %xmm0        # B[i][j][k]

    # i+1 and i-1 neighbors
    movq    -16(%rbp), %rax
    imulq   -16(%rbp), %rax      # n*n
    movsd   (%r10,%rax,8), %xmm1 # B[i+1][j][k]
    movsd   -8(%r10,%rax,8), %xmm2  # B[i-1][j][k]

    addsd   %xmm2, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm15, %xmm1

    # j+1 and j-1 neighbors
    movq    -16(%rbp), %rax
    movsd   (%r10,%rax,8), %xmm2 # B[i][j+1][k]
    movsd   -8(%r10,%rax,8), %xmm3 # B[i][j-1][k]

    addsd   %xmm3, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm15, %xmm2

    # k+1 and k-1 neighbors
    movsd   8(%r10), %xmm3       # B[i][j][k+1]
    movsd   -8(%r10), %xmm4      # B[i][j][k-1]

    addsd   %xmm4, %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    mulsd   %xmm15, %xmm3

    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    incq    %r12
    jmp     k_loop_BA

next_j_BA:
    incq    %r9
    jmp     j_loop_BA

next_i_BA:
    incq    %r8
    jmp     i_loop_BA

finish_BA:
    movq    -24(%rbp), %rax
    decq    %rax
    movq    %rax, -24(%rbp)
    jmp     timestep_loop

done:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
.align 8
.Lconst_0_125:
    .double 0.125
