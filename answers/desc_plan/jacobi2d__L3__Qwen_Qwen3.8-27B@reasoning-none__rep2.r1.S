.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %rbx          # A
    movq    %rcx, %r12          # B

    # stride = n * 8
    movq    %r13, %r15
    shlq    $3, %r15

    # 0.2 in ymm1
    movsd   $0.2, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    cmpq    $0, %r14
    jle     .Lend

    # interior_count = n - 2
    leaq    (%r13, $-2), %r9

    # vec_bound: max j such that we can do a vector starting at j
    # We need j+3 <= n-2, so j <= n-5
    # But the vector loop condition in the code is: j < n-4
    # Let's define vec_limit = n - 4. If j < vec_limit, we do vector.
    # j starts at 1.
    # If n=3, vec_limit = -1. j=1 is not < -1. Correct.
    # If n=4, vec_limit = 0. j=1 is not < 0. Correct.
    # If n=5, vec_limit = 1. j=1 is not < 1. Correct (interior count 3, no full vec of 4).
    # If n=6, vec_limit = 2. j=1 < 2. Do vec at j=1 (cols 1,2,3,4). Interior 1..4. Correct.
    # If n=7, vec_limit = 3. j=1 < 3. Do vec at j=1 (1-4). Next j=5. 5 < 3? No. Scalar for 5,6. Interior 1..5. Correct.
    
    leaq    (%r13, $-4), %r8    # vec_limit = n - 4

.Ltime:
    # Pass 1: A -> B
    movq    $1, %r10
.LrowA2B:
    cmpq    %r9, %r10
    jg      .Lpass1_done

    # baseA_i = A + i * stride
    imulq   %r15, %r10, %r11
    addq    %rbx, %r11

    # baseB_i = B + i * stride
    movq    %r15, %rax
    imulq   %r10, %rax
    addq    %r12, %rax

    movq    $1, %rcx

.LvecA2B:
    cmpq    %r8, %rcx
    jge     .LscalarA2B

    # addr = baseA_i + j * 8
    leaq    (%r11, %rcx, 8), %r10

    vmovupd (%r10), %ymm0             # center
    vmovupd -%r15(%r10), %ymm2        # up
    vmovupd %r15(%r10), %ymm3         # down
    vmovupd -8(%r10), %ymm4           # left
    vmovupd 8(%r10), %ymm5            # right

    vaddpd  %ymm2, %ymm0, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm8
    vaddpd  %ymm5, %ymm8, %ymm9
    vmulpd  %ymm1, %ymm9, %ymm10

    # Store to B at same j
    vmovupd %ymm10, (%rax, %rcx, 8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .LvecA2B

.LscalarA2B:
    cmpq    %r9, %rcx
    jg      .Lnext_row_A2B
.Lscalar_iter_A2B:
    leaq    (%r11, %rcx, 8), %r10
    movsd   (%r10), %xmm2
    movsd   -8(%r10), %xmm3
    movsd   8(%r10), %xmm4
    movsd   -%r15(%r10), %xmm5
    movsd   %r15(%r10), %xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   $0.2, %xmm2
    movsd   %xmm2, (%rax, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .Lscalar_iter_A2B

.Lnext_row_A2B:
    addq    $1, %r10
    cmpq    %r9, %r10
    jle     .LrowA2B

.Lpass1_done:
    # Pass 2: B -> A
    movq    $1, %r10
.LrowB2A:
    cmpq    %r9, %r10
    jg      .Ltime_done

    # baseB_i (source)
    imulq   %r15, %r10, %r11
    addq    %r12, %r11

    # baseA_i (dest)
    movq    %r15, %rax
    imulq   %r10, %rax
    addq    %rbx, %rax

    movq    $1, %rcx

.LvecB2A:
    cmpq    %r8, %rcx
    jge     .LscalarB2A

    leaq    (%r11, %rcx, 8), %r10

    vmovupd (%r10), %ymm0
    vmovupd -%r15(%r10), %ymm2
    vmovupd %r15(%r10), %ymm3
    vmovupd -8(%r10), %ymm4
    vmovupd 8(%r10), %ymm5

    vaddpd  %ymm2, %ymm0, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm8
    vaddpd  %ymm5, %ymm8, %ymm9
    vmulpd  %ymm1, %ymm9, %ymm10

    vmovupd %ymm10, (%rax, %rcx, 8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .LvecB2A

.LscalarB2A:
    cmpq    %r9, %rcx
    jg      .Lnext_row_B2A
.Lscalar_iter_B2A:
    leaq    (%r11, %rcx, 8), %r10
    movsd   (%r10), %xmm2
    movsd   -8(%r10), %xmm3
    movsd   8(%r10), %xmm4
    movsd   -%r15(%r10), %xmm5
    movsd   %r15(%r10), %xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   $0.2, %xmm2
    movsd   %xmm2, (%rax, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .Lscalar_iter_B2A

.Lnext_row_B2A:
    addq    $1, %r10
    cmpq    %r9, %r10
    jle     .LrowB2A

.Ltime_done:
    decq    %r14
    cmpq    $0, %r14
    jg      .Ltime

.Lend:
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
