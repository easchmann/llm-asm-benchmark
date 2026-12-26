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

    movq    %rdi, %r15         # tsteps
    movq    %rsi, %r14         # n
    movq    %rdx, %r13         # A
    movq    %rcx, %r12         # B

    # if n <= 2, return
    cmpq    $3, %r14
    jl      .Ldone

    # r8 = n*n (element offset for i-plane)
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r8          # r8 = n*n

    # r9 = n*n*8 (bytes for i-plane)
    shlq    $3, %rax
    movq    %rax, %r9          # r9 = n*n*8

    # r10 = n*8 (bytes per row)
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10         # r10 = n*8

    # main time loop
    xorl    %r11d, %r11d       # tstep = 0
.Ltstep_loop:
    cmpq    %r15, %r11
    jge     .Ldone

    # --- Step A -> B ---
    movq    $1, %rbx           # i
.Li_loop_ab:
    cmpq    %r14, %rbx
    jge     .Ldone_ab

    movq    $1, %rcx           # j
.Lj_loop_ab:
    cmpq    %r14, %rcx
    jge     .Lnext_i_ab

    movq    $1, %rdx           # k
.Lk_loop_ab:
    cmpq    %r14, %rdx
    jge     .Lnext_j_ab

    # compute A offset for (i,j,k)
    movq    %rbx, %rax
    imulq   %r14, %rax         # i*n
    addq    %rcx, %rax         # i*n + j
    imulq   %r14, %rax         # (i*n+j)*n
    addq    %rdx, %rax         # + k
    shlq    $3, %rax
    leaq    (%r13,%rax), %rsi  # A[i][j][k]

    movsd   (%rsi), %xmm0       # center
    movsd   8(%rsi), %xmm1      # k+1
    movsd   -8(%rsi), %xmm2     # k-1
    movsd   (%rsi,%r10), %xmm3  # j+1
    movq    %r10, %rax
    negq    %rax
    movsd   (%rsi,%rax), %xmm4  # j-1
    movsd   (%rsi,%r9), %xmm5   # i+1
    movq    %r9, %rax
    negq    %rax
    movsd   (%rsi,%rax), %xmm6  # i-1

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1        # sum of 6 neighbors

    # 6*center
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2

    subsd   %xmm2, %xmm1
    mulsd   .Lc125(%rip), %xmm1
    addsd   %xmm0, %xmm1

    leaq    (%r12,%rax), %rdi   # B[i][j][k]
    movsd   %xmm1, (%rdi)

    incq    %rdx
    jmp     .Lk_loop_ab

.Lnext_j_ab:
    incq    %rcx
    jmp     .Lj_loop_ab

.Lnext_i_ab:
    incq    %rbx
    jmp     .Li_loop_ab

.Ldone_ab:
    # --- Step B -> A ---
    movq    $1, %rbx
.Li_loop_ba:
    cmpq    %r14, %rbx
    jge     .Ldone_ba

    movq    $1, %rcx
.Lj_loop_ba:
    cmpq    %r14, %rcx
    jge     .Lnext_i_ba

    movq    $1, %rdx
.Lk_loop_ba:
    cmpq    %r14, %rdx
    jge     .Lnext_j_ba

    # compute B offset
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rsi  # B[i][j][k]

    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   -8(%rsi), %xmm2
    movsd   (%rsi,%r10), %xmm3
    movq    %r10, %rax
    negq    %rax
    movsd   (%rsi,%rax), %xmm4
    movsd   (%rsi,%r9), %xmm5
    movq    %r9, %rax
    negq    %rax
    movsd   (%rsi,%rax), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2

    subsd   %xmm2, %xmm1
    mulsd   .Lc125(%rip), %xmm1
    addsd   %xmm0, %xmm1

    leaq    (%r13,%rax), %rdi
    movsd   %xmm1, (%rdi)

    incq    %rdx
    jmp     .Lk_loop_ba

.Lnext_j_ba:
    incq    %rcx
    jmp     .Lj_loop_ba

.Lnext_i_ba:
    incq    %rbx
    jmp     .Li_loop_ba

.Ldone_ba:
    incq    %r11
    jmp     .Ltstep_loop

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
.Lc125:
    .double 0.125
    .size heat3d, .-heat3d
