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

    # n-2 = interior count
    movq    %r14, %rbx
    subq    $2, %rbx           # rbx = n-2

    # r8 = n*n (bytes per i-plane offset in doubles)
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r8          # r8 = n*n (element offset)

    # r9 = n*n*8 (bytes)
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
    # i from 1 to n-2
    movq    $1, %rbx           # i
.Li_loop_ab:
    cmpq    %r14, %rbx
    jge     .Ldone_ab

    # compute base A offset for i: (i*n)*n + 1? We'll handle later.
    # for j from 1 to n-2
    movq    $1, %rcx           # j
.Lj_loop_ab:
    cmpq    %r14, %rcx
    jge     .Lnext_i_ab

    # for k = 1 ... n-2, vectorized 4 doubles at a time if possible
    movq    $1, %rdx           # k

    # check if we can do at least 4 doubles: remaining = n-2 - k + 1
    movq    %r14, %rax
    subq    $2, %rax           # n-2 (max k)
    subq    %rdx, %rax
    addq    $1, %rax           # count = (n-2) - k + 1
    cmpq    $4, %rax
    jl      .Lk_scalar_ab

    # vectorized loop over k
.Lk_vec_ab:
    # compute base offset for A[i][j][k]
    movq    %rbx, %rax
    imulq   %r14, %rax         # i*n
    addq    %rcx, %rax         # i*n + j
    imulq   %r14, %rax         # (i*n+j)*n
    addq    %rdx, %rax         # + k
    shlq    $3, %rax
    movq    %rax, %rsi         # byte offset

    # A base pointer
    leaq    (%r13,%rsi), %rdi  # &A[i][j][k]

    # load center, k+1, k-1, j+1, j-1, i+1, i-1 (vectorized 4)
    # center
    vmovupd (%rdi), %ymm0
    # k+1
    vmovupd 8(%rdi), %ymm1
    # k-1
    vmovupd -8(%rdi), %ymm2
    # j+1 : offset + n*8
    vmovupd (%rdi,%r10), %ymm3
    # j-1 : offset - n*8
    vmovupd -0(%rdi), %ymm4
    # We'll handle j-1 by subtracting n*8
    movq    %r10, %rax
    negq    %rax
    vmovupd (%rdi,%rax), %ymm4

    # i+1 : offset + n*n*8
    vmovupd (%rdi,%r9), %ymm5
    # i-1 : offset - n*n*8
    movq    %r9, %rax
    negq    %rax
    vmovupd (%rdi,%rax), %ymm6

    # compute sum of neighbors: ymm1+ymm2+ymm3+ymm4+ymm5+ymm6
    vaddpd  %ymm2, %ymm1, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    # 6*center
    vaddpd  %ymm0, %ymm0, %ymm8
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm0, %ymm8, %ymm8   # 6*center

    vsubpd  %ymm8, %ymm7, %ymm7  # sum - 6*center

    # multiply by 0.125
    vmulpd  .Lc125(%rip), %ymm7, %ymm7

    # add center
    vaddpd  %ymm0, %ymm7, %ymm7

    # store to B[i][j][k]
    leaq    (%r12,%rsi), %rax
    vmovupd %ymm7, (%rax)

    # advance k by 4
    addq    $4, %rdx

    # check remaining
    movq    %r14, %rax
    subq    $2, %rax
    subq    %rdx, %rax
    addq    $1, %rax
    cmpq    $4, %rax
    jge     .Lk_vec_ab

    # fall through to scalar for remainder
.Lk_scalar_ab:
    cmpq    %r14, %rdx
    jge     .Lnext_k_ab

.Lk_loop_ab:
    # compute A offset
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %rsi   # A base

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
    addsd   %xmm6, %xmm1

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

    leaq    (%r12,%rax), %rcx   # B base
    movsd   %xmm1, (%rcx)

    incq    %rdx
    jmp     .Lk_loop_ab

.Lnext_k_ab:
    incq    %rcx               # j++
    jmp     .Lj_loop_ab

.Lnext_i_ab:
    incq    %rbx               # i++
    jmp     .Li_loop_ab

.Ldone_ab:
    # --- Step B -> A (same but swap A and B) ---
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
    jge     .Lnext_k_ba

    # B base
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rsi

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

    # store to A
    leaq    (%r13,%rax), %rcx
    movsd   %xmm1, (%rcx)

    incq    %rdx
    jmp     .Lk_loop_ba

.Lnext_k_ba:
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
    .align 32
.Lc125:
    .double 0.125, 0.125, 0.125, 0.125
    .size heat3d, .-heat3d
