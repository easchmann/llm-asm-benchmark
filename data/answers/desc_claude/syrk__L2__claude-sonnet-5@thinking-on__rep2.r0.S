# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# C = alpha * A * A^T + beta * C, restricted to the lower triangle
# (including the diagonal) of the n x n matrix C.  A is n x m, row-major.
#
# SysV AMD64 ABI arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # r12 = n
    mov     %rsi, %r13      # r13 = m
    mov     %rdx, %r14      # r14 = C
    mov     %rcx, %r15      # r15 = A

    movsd   %xmm0, %xmm8    # xmm8 = alpha (kept for whole function)
    movsd   %xmm1, %xmm9    # xmm9 = beta  (kept for whole function)

    xor     %rbx, %rbx      # rbx = i = 0

.Louter:
    cmp     %r12, %rbx      # compare i (rbx) with n (r12)
    jge     .Ldone          # if i >= n, finished

    # rowA_i (r10) = A + (i*m)*8
    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r10

    # rowC_i (r11) = C + (i*n)*8   (points at C[i][0])
    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %r11

    xor     %rbp, %rbp      # rbp = j = 0

.Linner:
    cmp     %rbx, %rbp      # compare j (rbp) with i (rbx)
    jg      .Linner_done    # if j > i, inner loop done

    # rowA_j (r9) = A + (j*m)*8
    mov     %rbp, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r9

    mov     %r10, %rcx      # rcx = iterator over row i of A
    mov     %r9,  %rdx      # rdx = iterator over row j of A
    mov     %r13, %rsi      # rsi = remaining count, starts at m

    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator = 0

.Lvec_loop:
    cmp     $4, %rsi
    jl      .Lvec_tail
    vmovupd (%rcx), %ymm3
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $32, %rcx
    add     $32, %rdx
    sub     $4, %rsi
    jmp     .Lvec_loop

.Lvec_tail:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2    # fold high 128 into low 128
    vhaddpd %xmm2, %xmm2, %xmm2    # xmm2[0] = sum of the 2 remaining lanes

.Lscalar_loop:
    cmp     $0, %rsi
    je      .Lscalar_done
    vmovsd  (%rcx), %xmm3
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    add     $8, %rcx
    add     $8, %rdx
    dec     %rsi
    jmp     .Lscalar_loop

.Lscalar_done:
    # xmm2 = dot(A[i,:], A[j,:])
    vmulsd  %xmm8, %xmm2, %xmm2        # dot * alpha
    vmovsd  (%r11,%rbp,8), %xmm3       # load C[i][j]
    vmulsd  %xmm9, %xmm3, %xmm3        # C[i][j] * beta
    vaddsd  %xmm3, %xmm2, %xmm2        # alpha*dot + beta*C[i][j]
    vmovsd  %xmm2, (%r11,%rbp,8)       # store back

    inc     %rbp
    jmp     .Linner

.Linner_done:
    inc     %rbx
    jmp     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size syrk, .-syrk
