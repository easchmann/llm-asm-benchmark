    .globl mvt
    .text
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbx      # rbx = y_2
    movq    %r9,  %rbp      # rbp = A

    # Row stride in bytes
    leaq    0(,%r12,8), %r8  # r8 = n * 8

    # n/4 for SIMD loop bounds
    movq    %r12, %rsi
    shrq    $2, %rsi        # rsi = n / 4

    # ========== Phase 1: x1 += A * y_1 ==========
    # x1[i] += sum_{j=0}^{n-1} A[i*n + j] * y_1[j]
    xorq    %rax, %rax
.Lp1_outer:
    cmpq    %rax, %r12
    jge     .Lp1_done

    # r9 = &A[i*n] = A + i*n*8
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%rbp,%rcx,8), %r9

    vpxor   %ymm0, %ymm0, %ymm0
    xorps   %xmm3, %xmm3       # scalar tail accumulator
    xorq    %rcx, %rcx         # byte offset within row

    # SIMD main loop: 4 doubles per iteration
    movq    %rsi, %rdx
.Lp1_inner:
    testq   %rdx, %rdx
    jle     .Lp1_tail
    vmovupd (%r9,%rcx),  %ymm1
    vmovupd (%r15,%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lp1_inner

.Lp1_tail:
    # Process remaining n%4 elements scalarly
    movq    %r12, %rdx
    andq    $3, %rdx
.Lp1_tail_loop:
    testq   %rdx, %rdx
    jle     .Lp1_reduce
    vmovsd  (%r9,%rcx),  %xmm1
    vmovsd  (%r15,%rcx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lp1_tail_loop

.Lp1_reduce:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm0
    vaddpd     %xmm1, %xmm0, %xmm0    # [a+c, b+d]
    vpermilpd  $1, %xmm0, %xmm1       # [b+d, a+c]
    vaddpd     %xmm1, %xmm0, %xmm0    # [a+b+c+d, a+b+c+d]

    # Add scalar tail accumulator
    vaddsd     %xmm3, %xmm0, %xmm0

    # x1[i] += total
    vmovsd     (%r13,%rax,8), %xmm1
    vaddsd     %xmm0, %xmm1, %xmm1
    vmovsd     %xmm1, (%r13,%rax,8)

    incq      %rax
    jmp       .Lp1_outer

.Lp1_done:
    # ========== Phase 2: x2 += A^T * y_2 ==========
    # x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]
    # Process 4 columns at a time
    xorq      %rax, %rax
.Lp2_outer:
    cmpq      %rax, %rsi
    jge       .Lp2_tail

    # rcx = &A[0][rax*4] = A + rax*32
    movq      %rax, %rcx
    shlq      $5, %rcx
    leaq      (%rbp,%rcx), %rcx

    vpxor     %ymm0, %ymm0, %ymm0

    xorq      %rdx, %rdx
.Lp2_inner:
    cmpq      %rdx, %r12
    jge       .Lp2_inner_done
    vmovupd   (%rcx), %ymm1
    vmovsd    (%rbx,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd    %ymm2, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    addq      %r8, %rcx
    incq      %rdx
    jmp       .Lp2_inner

.Lp2_inner_done:
    # Add to x2[rax*4 .. rax*4+3]
    movq      %rax, %rcx
    shlq      $5, %rcx
    vaddpd    (%r14,%rcx), %ymm0, %ymm0
    vmovupd   %ymm0, (%r14,%rcx)

    incq      %rax
    jmp       .Lp2_outer

.Lp2_tail:
    # Remaining columns: (n/4)*4 through n-1
    leaq      0(,%rsi,4), %rax

.Lp2_tail_col:
    cmpq      %rax, %r12
    jge       .Lp2_end

    # rcx = &A[0][rax]
    leaq      0(,%rax,8), %rcx
    leaq      (%rbp,%rcx), %rcx

    vmovsd    (%r14,%rax,8), %xmm0
    xorq      %rdx, %rdx
.Lp2_tail_inner:
    cmpq      %rdx, %r12
    jge       .Lp2_tail_col_done
    vmovsd    (%rcx), %xmm1
    vmovsd    (%rbx,%rdx,8), %xmm2
    vmulsd    %xmm1, %xmm2, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    addq      %r8, %rcx
    incq      %rdx
    jmp       .Lp2_tail_inner
.Lp2_tail_col_done:
    vmovsd    %xmm0, (%r14,%rax,8)
    incq      %rax
    jmp       .Lp2_tail_col

.Lp2_end:
    vzeroupper
    popq      %rbx
    popq      %r12
    popq      %r13
    popq      %r14
    popq      %r15
    popq      %rbp
    ret

    .size mvt, .-mvt
