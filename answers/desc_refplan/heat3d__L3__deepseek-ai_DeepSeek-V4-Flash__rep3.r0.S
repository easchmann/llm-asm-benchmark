    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # rdi -> 2 * tsteps
    addq    %rdi, %rdi               # rdi = 2 * tsteps

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %r15, %r15               # r15 = n*n
    shlq    $3, %r15                 # r15 = 8*n*n

    # Load 0.125 into ymm15
    vbroadcastsd .Lhalf(.rip), %ymm15

.Lhalfstep_loop:
    # rdx = src, rcx = dst
    # i runs from 1 to n-2
    movq    $1, %r8                  # i = 1
.Li_loop:
    cmpq    %rsi, %r8
    jge     .Lend_i_loop
    subq    $2, %rsi                 # temporarily n-2 for bound check
    cmpq    %rsi, %r8
    jge     .Lrestore_n_i
    addq    $2, %rsi                 # restore n

    # r9 = j = 1
    movq    $1, %r9
.Lj_loop:
    cmpq    %rsi, %r9
    jge     .Lend_j_loop
    subq    $2, %rsi
    cmpq    %rsi, %r9
    jge     .Lrestore_n_j
    addq    $2, %rsi

    # compute offset = ((i*n + j)*n)
    movq    %r8, %rax                # i
    imulq   %rsi, %rax               # i * n
    addq    %r9, %rax                # i*n + j
    imulq   %rsi, %rax               # (i*n + j)*n
    leaq    (%rdx,%rax,8), %rax      # rax = src + offset*8 = &A[i,j,0] (or B)
    movq    %rax, %r14               # r14 = dst line same position
    subq    %rdx, %r14
    addq    %rcx, %r14               # r14 = dst + offset*8

    # line pointers:
    movq    %rax, %rbx               # line i-1
    subq    %r15, %rbx
    movq    %rax, %rbp               # line i+1
    addq    %r15, %rbp
    movq    %rax, %r12               # line j-1
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12
    subq    %rsi, %r12               # 8*n bytes per j step
    movq    %rax, %r13               # line j+1
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13
    addq    %rsi, %r13

    # vector loop k from 1 to r11
    movq    $1, %r10                 # k = 1
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11                     # r11 = 1 + ((n-2) & -4)

.Lk_loop_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # load centre c at rax + 8*k
    vmovupd (%rax,%r10,8), %ymm0     # c
    vmovupd (%rbx,%r10,8), %ymm1     # up
    vmovupd (%rbp,%r10,8), %ymm2     # down
    vmovupd (%r12,%r10,8), %ymm3     # left
    vmovupd (%r13,%r10,8), %ymm4     # right
    vmovupd -8(%rax,%r10,8), %ymm5   # k-1
    vmovupd 8(%rax,%r10,8), %ymm6    # k+1

    # d_i = up + down - 2*centre
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1       # d_i

    # d_j = left + right - 2*centre
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3       # d_j

    # d_k = k-1 + k+1 - 2*centre
    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm2, %ymm5, %ymm5       # d_k

    # result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_loop_vec

.Lk_scalar:
    # scalar k from k to n-2 (inclusive)
    movq    %rsi, %r11
    subq    $2, %r11
.Lk_loop_scalar:
    cmpq    %r11, %r10
    jge     .Lend_k

    movsd   (%rax,%r10,8), %xmm0     # c
    movsd   (%rbx,%r10,8), %xmm1     # up
    movsd   (%rbp,%r10,8), %xmm2     # down
    movsd   (%r12,%r10,8), %xmm3     # left
    movsd   (%r13,%r10,8), %xmm4     # right
    movsd   -8(%rax,%r10,8), %xmm5   # k-1
    movsd   8(%rax,%r10,8), %xmm6    # k+1

    addsd   %xmm1, %xmm2
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm2             # d_i

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4             # d_j

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6             # d_k

    mulsd   %xmm15, %xmm2
    mulsd   %xmm15, %xmm4
    mulsd   %xmm15, %xmm6
    addsd   %xmm2, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm6, %xmm0

    movsd   %xmm0, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_loop_scalar

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lrestore_n_j:
    addq    $2, %rsi
    jmp     .Lend_j_loop

.Lend_j_loop:
    # restore n if we subtracted
    cmpq    %r8, %rsi
    jl      .Lrestore_n_i
    incq    %r8
    jmp     .Li_loop

.Lrestore_n_i:
    addq    $2, %rsi
    jmp     .Lend_i_loop

.Lend_i_loop:
    # swap src/dst
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalfstep_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.125
.size heat3d, .-heat3d
