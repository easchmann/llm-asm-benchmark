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
    subq    $8, %rsp

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r12        # B

    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, -8(%rbp)    # n-2

    movsd   .Lconst_0_125(%rip), %xmm15

timestep_loop:
    testq   %r15, %r15
    jz      done

    # --- first half: B from A ---
    movq    $1, %r9
i_loop_AB:
    cmpq    -8(%rbp), %r9
    jg      finish_AB

    movq    $1, %r10
j_loop_AB:
    cmpq    -8(%rbp), %r10
    jg      next_i_AB

    # base index for (i,j,1)
    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    imulq   %r14, %rax
    addq    $1, %rax
    leaq    (%r13,%rax,8), %r11   # &A[i][j][1]
    leaq    (%r12,%rax,8), %rbx   # &B[i][j][1]

    movq    $1, %rcx
k_loop_AB:
    cmpq    -8(%rbp), %rcx
    jg      next_j_AB

    movsd   (%r11), %xmm0          # A[i][j][k]
    movsd   -8(%r11), %xmm1        # A[i-1][j][k]
    movsd   8(%r11), %xmm2         # A[i+1][j][k]

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm15, %xmm2

    # j+1 and j-1 neighbors
    movq    %r14, %rax
    imulq   $8, %rax
    movsd   (%r11,%r14,8), %xmm1   # A[i][j+1][k]
    movsd   -8(%r11), %xmm4        # temporary
    movsd   -8(%r11,%rax), %xmm5   # A[i][j-1][k] correct
    # Fix: use correct addressing for A[i][j-1][k]
    leaq    -8(%r11), %xmm4        # placeholder, will replace
    movsd   -8(%r11,%rax), %xmm5   # this is wrong too, need to compute
    # Actually correct approach: A[i][j-1][k] = A[i][j][k] - n*8 bytes
    # r11 points to A[i][j][k]
    movsd   -8(%r11,%rax), %xmm5   # this is A[i][j-1][k] (since minus n*8)
    # Wait: -8(%r11,%rax) = *(r11 + rax - 8) = A[i][j+1][k-1] not j-1
    # Need to compute address of A[i][j-1][k]:
    # that is (i*n + j-1)*n + k = (i*n + j)*n + k - n = r11 - n*8
    movq    %r14, %rax
    imulq   $8, %rax
    movsd   (%r11,%r14,8), %xmm1   # A[i][j+1][k]
    subq    %rax, %r11             # temporarily
    movsd   (%r11), %xmm5          # A[i][j-1][k]
    addq    %rax, %r11             # restore

    addsd   %xmm5, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm15, %xmm1

    # k-1 and k+1 neighbors
    movsd   -8(%r11), %xmm4        # A[i][j][k-1]
    movsd   8(%r11), %xmm5         # A[i][j][k+1]
    addsd   %xmm4, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    mulsd   %xmm15, %xmm5

    addsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rbx)

    addq    $8, %r11
    addq    $8, %rbx
    incq    %rcx
    jmp     k_loop_AB

next_j_AB:
    incq    %r10
    jmp     j_loop_AB

next_i_AB:
    incq    %r9
    jmp     i_loop_AB

finish_AB:

    # --- second half: A from B ---
    movq    $1, %r9
i_loop_BA:
    cmpq    -8(%rbp), %r9
    jg      finish_BA

    movq    $1, %r10
j_loop_BA:
    cmpq    -8(%rbp), %r10
    jg      next_i_BA

    movq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    imulq   %r14, %rax
    addq    $1, %rax
    leaq    (%r12,%rax,8), %r11   # &B[i][j][1]
    leaq    (%r13,%rax,8), %rbx   # &A[i][j][1]

    movq    $1, %rcx
k_loop_BA:
    cmpq    -8(%rbp), %rcx
    jg      next_j_BA

    movsd   (%r11), %xmm0
    movsd   -8(%r11), %xmm1
    movsd   8(%r11), %xmm2

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm15, %xmm2

    # j+1 and j-1 neighbors
    movq    %r14, %rax
    imulq   $8, %rax
    movsd   (%r11,%r14,8), %xmm1   # B[i][j+1][k]
    subq    %rax, %r11
    movsd   (%r11), %xmm4          # B[i][j-1][k]
    addq    %rax, %r11
    addsd   %xmm4, %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm15, %xmm1

    # k-1 and k+1 neighbors
    movsd   -8(%r11), %xmm4
    movsd   8(%r11), %xmm5
    addsd   %xmm4, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    mulsd   %xmm15, %xmm5

    addsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rbx)

    addq    $8, %r11
    addq    $8, %rbx
    incq    %rcx
    jmp     k_loop_BA

next_j_BA:
    incq    %r10
    jmp     j_loop_BA

next_i_BA:
    incq    %r9
    jmp     i_loop_BA

finish_BA:
    decq    %r15
    jmp     timestep_loop

done:
    addq    $8, %rsp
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
