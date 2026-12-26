    .text
    .globl  heat3d
    .type   heat3d, @function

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

    movq    %rdi, %r14          # tsteps
    movq    %rsi, %rbx          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # constants
    movsd   .Lc125(%rip), %xmm15 # 0.125

    # n-2, n-1, n*n
    leaq    -2(%rbx), %r15      # n-2
    movq    %rbx, %rax
    imulq   %rbx, %rax
    movq    %rax, -8(%rbp)      # store n*n on stack

    # main tstep loop
.Ltstep_loop:
    # Forward pass: B = f(A)
    movq    $1, %r8             # i
.Li_fwd:
    cmpq    %r15, %r8
    jg      .Lfwd_done

    movq    $1, %r9             # j
.Lj_fwd:
    cmpq    %r15, %r9
    jg      .Lnext_i_fwd

    movq    $1, %r10            # k
.Lk_fwd:
    cmpq    %r15, %r10
    jg      .Lnext_j_fwd

    # compute idx = ((i*n)+j)*n + k
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax

    # pointer to A[i][j][k] and B[i][j][k]
    leaq    (%r12,%rax,8), %r11  # pA
    leaq    (%r13,%rax,8), %rcx  # pB

    movsd   (%r11), %xmm0        # center = A[i][j][k]
    movapd  %xmm0, %xmm1

    # offsets in elements: n*n for i±1, n for j±1, 1 for k±1
    movq    -8(%rbp), %rdx       # n*n
    # i+1
    movsd   (%r11,%rdx,8), %xmm2
    # i-1
    movq    %rdx, %rax
    negq    %rax
    movsd   (%r11,%rax,8), %xmm3

    # j+1
    movsd   (%r11,%rbx,8), %xmm4
    # j-1
    movq    %rbx, %rax
    negq    %rax
    movsd   (%r11,%rax,8), %xmm5

    # k+1
    movsd   8(%r11), %xmm6
    # k-1
    movsd   -8(%r11), %xmm7

    # compute 0.125*(sum of neighbors - 6*center)
    # sum neighbors
    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm5
    addsd   %xmm6, %xmm7
    addsd   %xmm5, %xmm3
    addsd   %xmm7, %xmm3        # xmm3 = sum of all 6 neighbors

    # 6*center
    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8        # 6*center

    subsd   %xmm8, %xmm3        # neighbors - 6*center
    mulsd   %xmm15, %xmm3       # *0.125
    addsd   %xmm1, %xmm3        # + center
    movsd   %xmm3, (%rcx)       # B = result

    incq    %r10
    jmp     .Lk_fwd
.Lnext_j_fwd:
    incq    %r9
    jmp     .Lj_fwd
.Lnext_i_fwd:
    incq    %r8
    jmp     .Li_fwd
.Lfwd_done:

    # Backward pass: A = f(B)
    movq    $1, %r8             # i
.Li_bwd:
    cmpq    %r15, %r8
    jg      .Lbwd_done

    movq    $1, %r9             # j
.Lj_bwd:
    cmpq    %r15, %r9
    jg      .Lnext_i_bwd

    movq    $1, %r10            # k
.Lk_bwd:
    cmpq    %r15, %r10
    jg      .Lnext_j_bwd

    # compute idx
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax

    leaq    (%r13,%rax,8), %r11 # pB
    leaq    (%r12,%rax,8), %rcx # pA

    movsd   (%r11), %xmm0        # center = B[i][j][k]
    movapd  %xmm0, %xmm1

    movq    -8(%rbp), %rdx       # n*n
    movsd   (%r11,%rdx,8), %xmm2
    movq    %rdx, %rax
    negq    %rax
    movsd   (%r11,%rax,8), %xmm3
    movsd   (%r11,%rbx,8), %xmm4
    movq    %rbx, %rax
    negq    %rax
    movsd   (%r11,%rax,8), %xmm5
    movsd   8(%r11), %xmm6
    movsd   -8(%r11), %xmm7

    addsd   %xmm2, %xmm3
    addsd   %xmm4, %xmm5
    addsd   %xmm6, %xmm7
    addsd   %xmm5, %xmm3
    addsd   %xmm7, %xmm3

    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8

    subsd   %xmm8, %xmm3
    mulsd   %xmm15, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx)       # A = result

    incq    %r10
    jmp     .Lk_bwd
.Lnext_j_bwd:
    incq    %r9
    jmp     .Lj_bwd
.Lnext_i_bwd:
    incq    %r8
    jmp     .Li_bwd
.Lbwd_done:

    decq    %r14
    jnz     .Ltstep_loop

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc125:
    .double 0.125
    .size   heat3d, .-heat3d
