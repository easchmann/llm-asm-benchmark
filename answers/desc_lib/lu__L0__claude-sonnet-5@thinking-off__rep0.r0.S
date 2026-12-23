# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Register usage within function:
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = k
#   rbx = info
#
# No external calls are made. fabs is done via masking the sign bit.

    .text
    .globl lu
    .type lu,@function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # A
    mov     %rdx, %r14          # ipiv
    xor     %rbx, %rbx          # info = 0
    xor     %r15, %r15          # k = 0

    # mask for fabs (clear sign bit) broadcast into xmm15
    mov     $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15
    punpcklqdq %xmm15, %xmm15   # xmm15 = [mask, mask]

    cmp     %r12, %r15
    jge     .Ldone

.Lk_loop:
    # p = k
    mov     %r15, %r8            # p = k
    # i = k+1
    lea     1(%r15), %r9

    # load current best abs value: A[p*n+k]
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm0
    andpd   %xmm15, %xmm0        # fabs

.Lpivot_loop:
    cmp     %r12, %r9
    jge     .Lpivot_done

    mov     %r9, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm1
    andpd   %xmm15, %xmm1        # fabs(A[i*n+k])

    ucomisd %xmm0, %xmm1
    jbe     .Lno_update_p
    movsd   %xmm1, %xmm0
    mov     %r9, %r8              # p = i

.Lno_update_p:
    inc     %r9
    jmp     .Lpivot_loop

.Lpivot_done:
    # ipiv[k] = p
    mov     %r8, (%r14,%r15,8)

    # check A[p*n+k] != 0.0
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm2   # A[p*n+k]
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jne     .Lpivot_nonzero

    # A[p*n+k] == 0.0
    test    %rbx, %rbx
    jnz     .Lskip_info_set
    lea     1(%r15), %rax
    mov     %rax, %rbx
.Lskip_info_set:
    jmp     .Lafter_swap_divide

.Lpivot_nonzero:
    cmp     %r8, %r15
    je      .Lskip_swap

    # swap rows k and p, for j = 0..n-1
    mov     %r15, %rax
    imul    %r12, %rax           # k*n
    lea     (%r13,%rax,8), %rsi  # &A[k*n]
    mov     %r8, %rax
    imul    %r12, %rax           # p*n
    lea     (%r13,%rax,8), %rdi  # &A[p*n]

    xor     %rcx, %rcx           # j = 0
.Lswap_loop:
    cmp     %r12, %rcx
    jge     .Lswap_done
    movsd   (%rsi,%rcx,8), %xmm4
    movsd   (%rdi,%rcx,8), %xmm5
    movsd   %xmm5, (%rsi,%rcx,8)
    movsd   %xmm4, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .Lswap_loop
.Lswap_done:

.Lskip_swap:
    # divide: for i = k+1..n-1: A[i*n+k] /= A[k*n+k]
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm6   # A[k*n+k]  (pivot element after possible swap)

    lea     1(%r15), %r9
.Ldiv_loop:
    cmp     %r12, %r9
    jge     .Ldiv_done
    mov     %r9, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm7
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%r13,%rax,8)
    inc     %r9
    jmp     .Ldiv_loop
.Ldiv_done:

.Lafter_swap_divide:
    # update: for i = k+1..n-1: for j = k+1..n-1: A[i*n+j] -= A[i*n+k]*A[k*n+j]
    lea     1(%r15), %r9          # i = k+1

.Lupdate_i_loop:
    cmp     %r12, %r9
    jge     .Lupdate_done

    # aik = A[i*n+k]
    mov     %r9, %rax
    imul    %r12, %rax
    mov     %rax, %rbp            # rbp = i*n  (row base for row i)
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm8   # aik

    # row base for row k
    mov     %r15, %rax
    imul    %r12, %rax
    mov     %rax, %r10             # r10 = k*n

    lea     1(%r15), %r11          # j = k+1

    # broadcast aik into ymm for vectorized path
    vmovddup %xmm8, %xmm9
    vinsertf128 $1, %xmm9, %ymm9, %ymm9   # ymm9 = [aik,aik,aik,aik]

.Lupdate_j_loop_vec:
    mov     %r12, %rax
    sub     %r11, %rax
    cmp     $4, %rax
    jl      .Lupdate_j_loop_scalar

    # load A[k*n + j .. j+3]
    lea     (%r13,%r10,8), %rcx
    lea     (%rcx,%r11,8), %rcx
    vmovupd (%rcx), %ymm10

    lea     (%r13,%rbp,8), %rdx
    lea     (%rdx,%r11,8), %rdx
    vmovupd (%rdx), %ymm11

    vmulpd  %ymm9, %ymm10, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm13
    vmovupd %ymm13, (%rdx)

    add     $4, %r11
    jmp     .Lupdate_j_loop_vec

.Lupdate_j_loop_scalar:
    cmp     %r12, %r11
    jge     .Lupdate_j_done

    mov     %r10, %rax
    add     %r11, %rax
    movsd   (%r13,%rax,8), %xmm10   # A[k*n+j]

    mov     %rbp, %rax
    add     %r11, %rax
    movsd   (%r13,%rax,8), %xmm11   # A[i*n+j]

    mulsd   %xmm8, %xmm10
    subsd   %xmm10, %xmm11
    movsd   %xmm11, (%r13,%rax,8)

    inc     %r11
    jmp     .Lupdate_j_loop_scalar

.Lupdate_j_done:
    inc     %r9
    jmp     .Lupdate_i_loop

.Lupdate_done:
    inc     %r15
    cmp     %r12, %r15
    jl      .Lk_loop

.Ldone:
    mov     %rbx, %rax

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lu,.-lu
