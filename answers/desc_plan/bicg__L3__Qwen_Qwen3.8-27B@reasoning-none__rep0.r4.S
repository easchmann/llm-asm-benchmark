.section .text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
      System V x86-64 calling convention:
      %rdi = m
      %rsi = n
      %rdx = A
      %rcx = s
      %r8  = q
      %r9  = p
      8(%rsp) = r
    */

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r14         /* r14 = m */
    movq    %rsi, %r15         /* r15 = n */
    movq    %rdx, %r12         /* r12 = A */
    movq    %r8,  %r13         /* r13 = q */
    movq    %r9,  %rbp         /* rbp = p */
    movq    8(%rsp), %r11      /* r11 = r (vector) */
    movq    %rcx, %r10         /* r10 = s */

    /*
      Zero out s[0..m-1]
      Use a loop that handles up to 8 doubles per iteration
    */
    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r10), %rdx       /* rdx = s */
    movq    %r14, %rcx         /* rcx = m */

.Lzero_loop:
    cmpq    $8, %rcx
    jl      .Lzero_tail
    vmovupd %ymm0, (%rdx)
    vmovupd %ymm0, 32(%rdx)
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .Lzero_loop

.Lzero_tail:
    testq   %rcx, %rcx
    jz      .Lzero_done
    /* Handle remaining 1-7 elements one by one for simplicity and safety */
    vmovupd %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero_tail
.Lzero_done:

    /*
      Main computation:
      Outer loop: i = 0 to n-1
        q[i] = sum_j A[i*m+j] * p[j]
        s[j] += A[i*m+j] * r[i]  (s already zeroed)
    */
    xorl    %ecx, %ecx         /* i = 0 */
    leaq    (%r12), %rdx       /* rdx = A + 0 (first row) */

.Louter_loop:
    /* Load r[i] and broadcast to ymm */
    movsd   0(%r11, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm4  /* ymm4 = [r[i], r[i], r[i], r[i]] */

    /* Initialize q accumulator (4 independent accumulators in ymm) */
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %xmm6, %xmm6, %xmm6  /* tail scalar accumulator */

    /* Set up inner loop pointers */
    leaq    (%rdx), %rsi       /* rsi = A[i*m + 0] */
    leaq    (%rbp), %r8        /* r8  = p + 0 */
    leaq    (%r10), %r9        /* r9  = s + 0 */
    movq    %r14, %r10         /* r10 = m (inner loop count) */

.Linner_loop:
    cmpq    $4, %r10
    jl      .Linner_tail

    /* Vectorized body: process 4 doubles */
    vmovupd 0(%rsi), %ymm0     /* ymm0 = A[i*m + j..j+3] */
    vmovupd 0(%r8),  %ymm1     /* ymm1 = p[j..j+3] */
    vmovupd 0(%r9),  %ymm2     /* ymm2 = s[j..j+3] */

    /* q_acc += A * p */
    vmulpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    /* s += A * r[i] */
    vmulpd  %ymm4, %ymm0, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, 0(%r9)

    /* Advance pointers */
    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Linner_loop

.Linner_tail:
    /* Handle remaining 1-3 elements */
    testq   %r10, %r10
    jz      .Linner_done

.Linner_tail_iter:
    /* Process one element at a time */
    vmovsd  0(%rsi), %xmm0     /* xmm0 = A[i*m+j] */
    vmulsd  0(%r8),  %xmm0, %xmm0   /* xmm0 = A * p[j] */

    /* Add to tail scalar accumulator */
    vaddsd  %xmm0, %xmm6, %xmm6

    /* Load s[j], compute A*r[i], add to s[j] */
    vmovsd  0(%rsi), %xmm1     /* reload A[i*m+j] */
    vmulsd  %xmm4,  %xmm1, %xmm1  /* xmm1 = A * r[i] */
    vaddsd  0(%r9),  %xmm1, %xmm1  /* xmm1 = s[j] + A*r[i] */
    vmovsd  %xmm1, 0(%r9)          /* store s[j] */

    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .Linner_tail_iter

.Linner_done:

    /* Now sum up ymm3 (4 lanes) and add xmm6 (tail scalar accumulation) */
    /* First, horizontal sum of ymm3 */
    vextractf128 $1, %ymm3, %xmm1
    vextractf128 $0, %ymm3, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    /* Now xmm3 has [lane0+lane2, lane1+lane3, 0, 0] */
    vshufpd $4, %xmm3, %xmm3, %xmm3
    /* Now xmm3 has [lane0+lane2+lane1+lane3, ...] in lane 0 */
    vaddsd  %xmm6, %xmm3, %xmm3  /* Add tail contributions */

    /* Store q[i] */
    vmovsd  %xmm3, 0(%r13, %rcx, 8)

    /* Advance to next row */
    addq    %r14, %rdx       /* rdx += m (next row) */
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size bicg, .-bicg
