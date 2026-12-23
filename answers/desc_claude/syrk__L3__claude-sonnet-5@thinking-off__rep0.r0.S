# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# For each i in [0,n), for each j in [0,i]:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]
#
# Strategy: iterate i from 0..n-1, j from 0..i, compute dot product of
# row i and row j of A (length m), then combine with C.

    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Save args we need across calls
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A
    movsd   %xmm0, -8(%rsp)    # spill alpha (not strictly needed, but safe)
    # We'll keep alpha in xmm2, beta in xmm3 for the loops
    movsd   %xmm0, %xmm2       # alpha
    movsd   %xmm1, %xmm3       # beta

    testq   %r8, %r8
    jle     .Ldone

    xorq    %r12, %r12         # i = 0

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # row_i = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # r13 = pointer to A row i

    # C row base: C + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r14   # r14 = pointer to C row i base

    xorq    %r15, %r15         # j = 0

.Lcol_loop:
    cmpq    %r12, %r15
    jg      .Lcol_done         # j > i -> done with this row

    # row_j = A + j*m*8
    movq    %r15, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbx    # rbx = pointer to A row j

    # Compute dot product of row_i (r13) and row_j (rbx), length m (r9)
    xorq    %rcx, %rcx         # k = 0
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator (4 doubles)

    movq    %r9, %rbp
    andq    $-4, %rbp          # rbp = m rounded down to multiple of 4

.Ldot_vec:
    cmpq    %rbp, %rcx
    jge     .Ldot_vec_done
    vmovupd (%r13,%rcx,8), %ymm5
    vmovupd (%rbx,%rcx,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Ldot_vec

.Ldot_vec_done:
    # horizontal sum of ymm4 into xmm4 (scalar)
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4 low = sum

.Ldot_scalar:
    cmpq    %r9, %rcx
    jge     .Ldot_done
    vmovsd  (%r13,%rcx,8), %xmm5
    vmovsd  (%rbx,%rcx,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     .Ldot_scalar

.Ldot_done:
    # xmm4 = dot product
    # result = beta * C[i,j] + alpha * dot
    vmulsd  %xmm2, %xmm4, %xmm5    # alpha * dot
    vmovsd  (%r14,%r15,8), %xmm6   # C[i,j]
    vmulsd  %xmm3, %xmm6, %xmm6    # beta * C[i,j]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%r15,8)

    incq    %r15
    jmp     .Lcol_loop

.Lcol_done:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
