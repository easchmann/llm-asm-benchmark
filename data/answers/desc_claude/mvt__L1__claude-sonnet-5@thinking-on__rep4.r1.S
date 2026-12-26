    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # n
    mov     %rsi, %r13      # x1
    mov     %rdx, %r14      # x2
    mov     %rcx, %r15      # y_1
    mov     %r8,  %rbx      # y_2
    mov     %r9,  %rbp      # A

    #------------------------------------------------------------
    # Loop 1: for i in 0..n-1: x1[i] += sum_j A[i*n+j]*y_1[j]
    #------------------------------------------------------------
    xor     %r10, %r10          # i = 0
.L1_loop:
    cmp     %r10, %r12
    jle     .L1_done

    mov     %r10, %rax
    imul    %r12, %rax          # rax = i*n
    lea     (%rbp,%rax,8), %r9  # r9 = rowPtr = A + i*n*8

    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3 # scalar tail accumulator

    xor     %rcx, %rcx          # j = 0
.L1_inner_vec:
    mov     %rcx, %rax
    add     $4, %rax
    cmp     %rax, %r12
    jl      .L1_inner_tail

    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    jmp     .L1_inner_vec

.L1_inner_tail:
    cmp     %rcx, %r12
    jle     .L1_reduce

    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3

    inc     %rcx
    jmp     .L1_inner_tail

.L1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0

    vmovsd  (%r13,%r10,8), %xmm4
    addsd   %xmm0, %xmm4
    vmovsd  %xmm4, (%r13,%r10,8)

    inc     %r10
    jmp     .L1_loop
.L1_done:

    #------------------------------------------------------------
    # Loop 2: for j in 0..n-1 (row), broadcast y_2[j],
    #         x2[i] += A[j*n+i]*y_2[j] for all i
    #------------------------------------------------------------
    xor     %rcx, %rcx          # j = 0
.L2_loop:
    cmp     %rcx, %r12
    jle     .L2_done

    mov     %rcx, %rax
    imul    %r12, %rax          # rax = j*n
    lea     (%rbp,%rax,8), %r9  # r9 = rowPtr = A + j*n*8

    vbroadcastsd (%rbx,%rcx,8), %ymm5   # ymm5 = y_2[j] replicated

    xor     %r10, %r10          # i = 0
.L2_inner_vec:
    mov     %r10, %rax
    add     $4, %rax
    cmp     %rax, %r12
    jl      .L2_inner_tail

    vmovupd (%r9,%r10,8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd (%r14,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r10,8)

    add     $4, %r10
    jmp     .L2_inner_vec

.L2_inner_tail:
    cmp     %r10, %r12
    jle     .L2_inner_done

    vmovsd  (%r9,%r10,8), %xmm1
    mulsd   %xmm5, %xmm1
    vmovsd  (%r14,%r10,8), %xmm2
    addsd   %xmm1, %xmm2
    vmovsd  %xmm2, (%r14,%r10,8)

    inc     %r10
    jmp     .L2_inner_tail

.L2_inner_done:
    inc     %rcx
    jmp     .L2_loop
.L2_done:

    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mvt, .-mvt
