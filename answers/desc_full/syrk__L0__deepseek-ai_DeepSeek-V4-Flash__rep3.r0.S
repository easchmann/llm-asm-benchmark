.text
.globl syrk
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # m
    movq    %rdx, %r13          # C
    movq    %rcx, %r12          # A

    # ----------------------------------------------------------
    # Loop over i = 0 .. n-1
    xorq    %r10, %r10          # i = 0
.Li_loop:
    cmpq    %r15, %r10
    jge     .Ldone

    # Compute base = i*n
    movq    %r10, %rax
    imulq   %r15, %rax          # i*n
    movq    %rax, %r11          # r11 = i*n

    # ----------------------------------------------------------
    # First inner loop: C[i*n + j] *= beta  for j = 0..i
    # We'll do a vectorized loop over j, but since i is runtime, 
    # we'll process elements possibly one-by-one with SSE.
    xorq    %r9, %r9            # j = 0
    movsd   %xmm1, %xmm2        # beta in xmm2
    # Broadcast beta to both lanes for 2-wide processing
    unpcklpd %xmm2, %xmm2       # now xmm2 = [beta,beta]

.Lbeta_loop:
    cmpq    %r10, %r9           # j <= i?
    jg      .Lbeta_done

    # Try to process 2 doubles at a time if i-j >= 1
    leaq    (%r11,%r9), %rax    # idx = i*n + j
    leaq    (%r13,%rax,8), %rbx # &C[idx]
    # Check if we can do 2-wide:
    movq    %r10, %rdx
    subq    %r9, %rdx           # i - j
    cmpq    $1, %rdx
    jl      .Lbeta_scalar

    # Vector path: 2 elements
    movupd  (%rbx), %xmm3
    mulpd   %xmm2, %xmm3
    movupd  %xmm3, (%rbx)
    addq    $2, %r9
    jmp     .Lbeta_loop

.Lbeta_scalar:
    movsd   (%rbx), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbx)
    incq    %r9
    jmp     .Lbeta_loop

.Lbeta_done:
    # ----------------------------------------------------------
    # Second part: for k = 0..m-1
    xorq    %r8, %r8            # k = 0
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lk_done

    # Load A[i*m + k]
    movq    %r10, %rax
    imulq   %r14, %rax          # i*m
    addq    %r8, %rax           # + k
    leaq    (%r12,%rax,8), %rbx # &A[i*m + k]
    movsd   (%rbx), %xmm4       # a_ik
    # Broadcast alpha * a_ik to a 2-lane vector (for possible 2-wide j)
    mulsd   %xmm0, %xmm4        # alpha * a_ik
    unpcklpd %xmm4, %xmm4       # xmm4 = [alpha*a_ik, alpha*a_ik]

    # Now inner j loop: for j = 0..i
    xorq    %r9, %r9            # j = 0
.Lj_loop:
    cmpq    %r10, %r9
    jg      .Lj_done

    # Compute index: (i*n + j) for C, and (j*m + k) for A
    movq    %r11, %rax
    addq    %r9, %rax           # i*n + j
    leaq    (%r13,%rax,8), %rbx # &C[i*n + j]

    # Compute A[j*m + k]
    movq    %r9, %rax
    imulq   %r14, %rax          # j*m
    addq    %r8, %rax           # + k
    leaq    (%r12,%rax,8), %rcx # &A[j*m + k]
    movsd   (%rcx), %xmm5       # a_jk

    # Try 2-wide if possible
    movq    %r10, %rdx
    subq    %r9, %rdx
    cmpq    $1, %rdx
    jl      .Lj_scalar

    # Vector: load C[0..1], load A[j*m+k] and A[(j+1)*m+k]
    movupd  (%rbx), %xmm6       # C_i_j, C_i_j1
    movsd   (%rcx), %xmm5
    # Need A[(j+1)*m + k]
    movq    %r9, %rax
    incq    %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm7
    unpcklpd %xmm7, %xmm5       # xmm5 = [a_jk, a_j1k]
    mulpd   %xmm4, %xmm5        # alpha*a_ik * [a_jk, a_j1k]
    addpd   %xmm5, %xmm6
    movupd  %xmm6, (%rbx)
    addq    $2, %r9
    jmp     .Lj_loop

.Lj_scalar:
    movsd   (%rbx), %xmm6
    mulsd   %xmm4, %xmm5        # alpha*a_ik * a_jk
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rbx)
    incq    %r9
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Lk_loop

.Lk_done:
    # Next i
    incq    %r10
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
