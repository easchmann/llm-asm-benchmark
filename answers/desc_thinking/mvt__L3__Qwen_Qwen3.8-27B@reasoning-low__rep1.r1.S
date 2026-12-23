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

    # Precompute n/4
    movq    %r12, %rsi
    shrq    $2, %rsi        # rsi = n / 4

    # Row stride in bytes
    leaq    0(,%r12,8), %r8  # r8 = n * 8

    # ========== Phase 1: x1 += A * y_1 ==========
    xorq    %rax, %rax
.Lx1_outer:
    cmpq    %rax, %r12
    jge     .Lx1_done

    # r9 = &A[i*n]
    leaq    0(,%rax,8), %r9
    leaq    (%rbp,%r9), %r9

    vpxor   %ymm0, %ymm0, %ymm0

    xorq    %rcx, %rcx
    movq    %rsi, %rdx
.Lx1_inner:
    testq   %rdx, %rdx
    jle     .Lx1_tail
    vmovupd (%r9,%rcx),  %ymm1
    vmovupd (%r15,%rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    decq    %rdx
    jmp     .Lx1_inner

.Lx1_tail:
    movq    %r12, %rdx
    andq    $3, %rdx
.Lx1_tail_loop:
    testq   %rdx, %rdx
    jle     .Lx1_reduce
    vmovsd  (%r9,%rcx),  %xmm1
    vmovsd  (%r15,%rcx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lx1_tail_loop

.Lx1_reduce:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vpermilpd  $0x01, %ymm0, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    # ymm0 = [a+b, a+b, c+d, c+d]
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    # xmm0 = [a+b+c+d, a+b+c+d]
    vmovsd     (%r13,%rax,8), %xmm1
    vaddsd     %xmm0, %xmm1, %xmm1
    vmovsd     %xmm1, (%r13,%rax,8)

    incq      %rax
    jmp       .Lx1_outer

.Lx1_done:
    # ========== Phase 2: x2 += A^T * y_2 ==========
    # x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
    # Process 4 columns at a time.
    xorq      %rax, %rax
.Lx2_outer:
    cmpq      %rax, %rsi
    jge       .Lx2_tail

    # rcx = &A[0][rax*4] = A + rax*32
    movq      %rax, %rcx
    shlq      $5, %rcx
    leaq      (%rbp,%rcx), %rcx

    vpxor     %ymm0, %ymm0, %ymm0

    xorq      %rdx, %rdx
.Lx2_inner:
    cmpq      %rdx, %r12
    jge       .Lx2_inner_done
    vmovupd   (%rcx), %ymm1
    vmovsd    (%rbx,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd    %ymm2, %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    addq      %r8, %rcx
    incq      %rdx
    jmp       .Lx2_inner

.Lx2_inner_done:
    # Add to x2[rax*4 .. rax*4+3]
    movq      %rax, %rcx
    shlq      $5, %rcx
    vaddpd    (%r14,%rcx), %ymm0, %ymm0
    vmovupd   %ymm0, (%r14,%rcx)

    incq      %rax
    jmp       .Lx2_outer

.Lx2_tail:
    # Remaining columns: from (n/4)*4 to n-1
    movq      %rsi, %rax
    leaq      0(,%rax,4), %rax

.Lx2_tail_col:
    cmpq      %rax, %r12
    jge       .Lx2_end

    leaq      0(,%rax,8), %rcx
    leaq      (%rbp,%rcx), %rcx

    vmovsd    (%r14,%rax,8), %xmm0
    xorq      %rdx, %rdx
.Lx2_tail_inner:
    cmpq      %rdx, %r12
    jge       .Lx2_tail_col_done
    vmovsd    (%rcx), %xmm1
    vmovsd    (%rbx,%rdx,8), %xmm2
    vmulsd    %xmm1, %xmm2, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    addq      %r8, %rcx
    incq      %rdx
    jmp       .Lx2_tail_inner
.Lx2_tail_col_done:
    vmovsd    %xmm0, (%r14,%rax,8)
    incq      %rax
    jmp       .Lx2_tail_col

.Lx2_end:
    vzeroupper
    popq      %rbx
    popq      %r12
    popq      %r13
    popq      %r14
    popq      %r15
    popq      %rbp
    ret

    .size mvt, .-mvt
