# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# tmp[i] = sum_j A[i*n+j] * x[j]        (i = 0..m-1)
# y[j]   = sum_i A[i*n+j] * tmp[i]      (j = 0..n-1)

.text
.globl atax
.type atax,@function
atax:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Zero y[0..n-1]
    xorl    %eax, %eax
    movq    %rsi, %r10          # n
zero_y_loop:
    cmpq    %r10, %rax
    jge     zero_y_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     zero_y_loop
zero_y_done:

    xorq    %r11, %r11          # i = 0 (row index)

row_loop:
    cmpq    %rdi, %r11           # i < m ?
    jge     row_loop_done

    # compute dot = sum_j A[i*n+j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax           # j = 0

    movq    %r11, %r12
    imulq   %rsi, %r12           # r12 = i*n
    leaq    (%rdx,%r12,8), %r13  # r13 = &A[i*n]

    movq    %rsi, %r14
    andq    $-4, %r14            # n rounded down to multiple of 4

dot_vec_loop:
    cmpq    %r14, %rax
    jge     dot_vec_done
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     dot_vec_loop
dot_vec_done:

    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm4   # xmm4 = scalar accumulator (dot so far)

dot_scalar_loop:
    cmpq    %rsi, %rax
    jge     dot_scalar_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    incq    %rax
    jmp     dot_scalar_loop
dot_scalar_done:

    vmovsd  %xmm4, (%r9,%r11,8)  # tmp[i] = dot

    # y[j] += A[i*n+j] * tmp[i]   for all j
    vmovddup %xmm4, %xmm5         # broadcast tmp[i] into low 2 lanes
    vinsertf128 $1, %xmm5, %ymm5, %ymm5   # ymm5 = tmp[i] broadcast to all 4 lanes

    xorq    %rax, %rax            # j = 0

y_vec_loop:
    cmpq    %r14, %rax
    jge     y_vec_done
    vmovupd (%r13,%rax,8), %ymm1   # A[i*n+j .. j+3]
    vmovupd (%r8,%rax,8), %ymm2    # y[j .. j+3]
    vmulpd  %ymm1, %ymm5, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    jmp     y_vec_loop
y_vec_done:

y_scalar_loop:
    cmpq    %rsi, %rax
    jge     y_scalar_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     y_scalar_loop
y_scalar_done:

    incq    %r11
    jmp     row_loop

row_loop_done:
    vzeroupper

    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size atax,.-atax
