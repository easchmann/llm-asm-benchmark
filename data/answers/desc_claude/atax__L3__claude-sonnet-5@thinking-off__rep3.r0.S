# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp[i] = sum_j A[i*n+j] * x[j]      for i in [0, m)
# y[j]   = sum_i A[i*n+j] * tmp[i]    for j in [0, n)
#
# Arguments (System V AMD64):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

.text
.globl atax
.type atax,@function
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbx      # y
    movq    %r9,  %rdi      # tmp   (reuse rdi, m already saved in r12)

    # --- Zero y[0..n-1] ---
    xorq    %rax, %rax
.zero_y:
    cmpq    %r13, %rax
    jge     .zero_y_done
    movq    $0, (%rbx,%rax,8)
    incq    %rax
    jmp     .zero_y
.zero_y_done:

    # --- For each row i: compute tmp[i] = dot(A_row_i, x), and accumulate y += tmp[i] * A_row_i ---
    xorq    %r10, %r10       # r10 = i
.row_loop:
    cmpq    %r12, %r10
    jge     .done

    # row pointer: A + i*n*8
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r9   # r9 = row pointer (A + i*n)

    xorq    %rcx, %rcx           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator for dot product

    movq    %r13, %r8            # n
    movq    %r8, %rdx
    andq    $-4, %rdx            # n rounded down to multiple of 4

.dot_loop_vec:
    cmpq    %rdx, %rcx
    jge     .dot_loop_tail
    vmovupd (%r9,%rcx,8), %ymm1      # A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2     # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .dot_loop_vec

.dot_loop_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3     # xmm3 holds scalar sum so far

.dot_loop_scalar:
    cmpq    %r8, %rcx
    jge     .dot_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .dot_loop_scalar

.dot_done:
    # tmp[i] = xmm3
    vmovsd  %xmm3, (%rdi,%r10,8)

    # Now accumulate y[j] += tmp[i] * A[i][j] for j in [0,n)
    vmovddup %xmm3, %xmm4           # broadcast scalar into low 64 of xmm4 (dup low)
    vinsertf128 $1, %xmm4, %ymm4, %ymm4  # broadcast across ymm (both halves same lo value)
    vbroadcastsd (%rdi,%r10,8), %ymm4    # proper broadcast of tmp[i] into all 4 lanes

    xorq    %rcx, %rcx
.acc_loop_vec:
    cmpq    %rdx, %rcx
    jge     .acc_loop_tail
    vmovupd (%rbx,%rcx,8), %ymm1      # y[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm2       # A[i][j..j+3]
    vfmadd231pd %ymm4, %ymm2, %ymm1
    vmovupd %ymm1, (%rbx,%rcx,8)
    addq    $4, %rcx
    jmp     .acc_loop_vec

.acc_loop_tail:
    cmpq    %r8, %rcx
    jge     .acc_done
    vmovsd  (%rbx,%rcx,8), %xmm1
    vmovsd  (%r9,%rcx,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .acc_loop_tail

.acc_done:
    incq    %r10
    jmp     .row_loop

.done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, .-atax
