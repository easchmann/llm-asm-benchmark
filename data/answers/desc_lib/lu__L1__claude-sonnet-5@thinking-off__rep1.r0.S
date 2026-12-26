# long lu(long n, double *A, long *ipiv)
#
# rdi = n
# rsi = A
# rdx = ipiv
#
# System V AMD64 calling convention, no external calls.

.text
.globl lu
.type lu, @function
lu:
    # Save args
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp        # align stack (we pushed 6 regs = 48 bytes, plus this 8 = 56; +8 return = 64, 16-aligned)

    # r12 = n, r13 = A, r14 = ipiv
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14

    xor     %r15, %r15      # info = 0 (long)

    xor     %rbx, %rbx      # k = 0

.Lk_loop:
    cmp     %r12, %rbx
    jge     .Ldone

    # find pivot: p = row index i in [k, n-1] with max |A[i][k]|, smallest such i
    mov     %rbx, %rbp      # p = k
    # load A[k][k] as current max abs value
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax      # idx = k*n + k
    lea     (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    # abs
    movapd  %xmm0, %xmm1
    mov     $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm2
    andpd   %xmm2, %xmm1    # xmm1 = |A[k][k]| = current max

    lea     1(%rbx), %rsi   # i = k+1
.Lpivot_loop:
    cmp     %r12, %rsi
    jge     .Lpivot_done

    mov     %rsi, %rax
    imul    %r12, %rax
    add     %rbx, %rax       # idx = i*n + k
    lea     (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    movapd  %xmm0, %xmm3
    andpd   %xmm2, %xmm3     # |A[i][k]|

    comisd  %xmm1, %xmm3
    jbe     .Lno_update
    movapd  %xmm3, %xmm1
    mov     %rsi, %rbp       # p = i

.Lno_update:
    inc     %rsi
    jmp     .Lpivot_loop

.Lpivot_done:
    # ipiv[k] = p
    mov     %rbp, (%r14,%rbx,8)

    # check A[p][k] != 0
    mov     %rbp, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    lea     (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jne     .Lnonzero

    # A[p][k] == 0
    test    %r15, %r15
    jnz     .Lskip_info
    lea     1(%rbx), %rax
    mov     %rax, %r15
.Lskip_info:
    jmp     .Lupdate_block

.Lnonzero:
    # swap rows k and p of A (all n columns), only if p != k
    cmp     %rbx, %rbp
    je      .Lno_swap

    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rsi   # &A[k][0]

    mov     %rbp, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rdi   # &A[p][0]

    xor     %rcx, %rcx            # j = 0
.Lswap_loop:
    cmp     %r12, %rcx
    jge     .Lno_swap

    movsd   (%rsi,%rcx,8), %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    movsd   %xmm0, (%rdi,%rcx,8)

    inc     %rcx
    jmp     .Lswap_loop

.Lno_swap:
    # for i = k+1 to n-1: A[i][k] /= A[k][k]
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbx, %rax            # idx of A[k][k]
    lea     (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm1         # pivot value

    lea     1(%rbx), %rsi         # i = k+1
.Ldiv_loop:
    cmp     %r12, %rsi
    jge     .Lupdate_block

    mov     %rsi, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx)

    inc     %rsi
    jmp     .Ldiv_loop

.Lupdate_block:
    # for i = k+1 to n-1:
    #   for j = k+1 to n-1:
    #     A[i][j] -= A[i][k] * A[k][j]
    lea     1(%rbx), %rsi         # i = k+1
.Lrow_loop:
    cmp     %r12, %rsi
    jge     .Lk_next

    # A[i][k]
    mov     %rsi, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    lea     (%r13,%rax,8), %rcx
    movsd   (%rcx), %xmm1          # xmm1 = A[i][k]

    # row base for row i: &A[i][0]
    mov     %rsi, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r9     # r9 = &A[i][0]

    # row base for row k: &A[k][0]
    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r10    # r10 = &A[k][0]

    lea     1(%rbx), %rcx          # j = k+1
.Lcol_loop:
    cmp     %r12, %rcx
    jge     .Lrow_next

    movsd   (%r9,%rcx,8), %xmm0    # A[i][j]
    movsd   (%r10,%rcx,8), %xmm2   # A[k][j]
    mulsd   %xmm1, %xmm2           # A[i][k]*A[k][j]
    subsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)

    inc     %rcx
    jmp     .Lcol_loop

.Lrow_next:
    inc     %rsi
    jmp     .Lrow_loop

.Lk_next:
    inc     %rbx
    jmp     .Lk_loop

.Ldone:
    mov     %r15, %rax

    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size lu, .-lu
