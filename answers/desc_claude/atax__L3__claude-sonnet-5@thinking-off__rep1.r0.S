# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp[i] = sum_j A[i*n+j] * x[j]      for i in [0, m)
# y[j]   = sum_i A[i*n+j] * tmp[i]    for j in [0, n)
#
# Arguments (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

.globl atax
.type atax,@function

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r10          # m
    movq    %rsi, %r11          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # x
    movq    %r8,  %r14          # y
    movq    %r9,  %r15          # tmp

    # ---- Step 1: zero y[0..n-1] ----
    xorl    %eax, %eax
.zero_y:
    cmpq    %r11, %rax
    jge     .zero_y_done
    movq    $0, (%r14,%rax,8)
    incq    %rax
    jmp     .zero_y
.zero_y_done:

    # ---- Step 2: for each row i, compute tmp[i] = dot(A[i,:], x) ----
    xorq    %rbx, %rbx          # i = 0
.row_loop:
    cmpq    %r10, %rbx
    jge     .row_loop_done

    movq    %rbx, %rax
    imulq   %r11, %rax          # rax = i*n
    leaq    (%r12,%rax,8), %r8  # r8 = &A[i*n]   (row pointer)

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rcx, %rcx          # j = 0

    movq    %r11, %rdx
    andq    $-4, %rdx           # n rounded down to multiple of 4

.col_loop_vec:
    cmpq    %rdx, %rcx
    jge     .col_loop_vec_done
    vmovupd (%r8,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .col_loop_vec
.col_loop_vec_done:

    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3  # xmm3 = running scalar sum

.col_loop_scalar:
    cmpq    %r11, %rcx
    jge     .col_loop_scalar_done
    vmovsd  (%r8,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .col_loop_scalar
.col_loop_scalar_done:

    vmovsd  %xmm3, (%r15,%rbx,8)   # tmp[i] = sum

    incq    %rbx
    jmp     .row_loop
.row_loop_done:

    # ---- Step 3: y += A^T * tmp, i.e. for each i, for each j: y[j] += A[i,j]*tmp[i] ----
    xorq    %rbx, %rbx          # i = 0
.row_loop2:
    cmpq    %r10, %rbx
    jge     .row_loop2_done

    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12,%rax,8), %r8  # row pointer A[i*n]

    vmovsd  (%r15,%rbx,8), %xmm3     # tmp[i] scalar
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast tmp[i] into ymm3

    xorq    %rcx, %rcx
    movq    %r11, %rdx
    andq    $-4, %rdx

.col_loop2_vec:
    cmpq    %rdx, %rcx
    jge     .col_loop2_vec_done
    vmovupd (%r8,%rcx,8), %ymm1      # A[i, j..j+3]
    vmovupd (%r14,%rcx,8), %ymm2     # y[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .col_loop2_vec
.col_loop2_vec_done:

.col_loop2_scalar:
    cmpq    %r11, %rcx
    jge     .col_loop2_scalar_done
    vmovsd  (%r8,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rcx,8)
    incq    %rcx
    jmp     .col_loop2_scalar
.col_loop2_scalar_done:

    incq    %rbx
    jmp     .row_loop2
.row_loop2_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, . - atax
