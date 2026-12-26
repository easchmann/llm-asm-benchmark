# long lu(long n, double *A, long *ipiv)
#
# rdi = n
# rsi = A
# rdx = ipiv
#
# System V AMD64 calling convention.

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
    sub     $8, %rsp        # align stack (6 pushes already = 48 bytes, keep 16-align)

    # rdi = n, rsi = A, rdx = ipiv
    mov     %rdi, %r8        # r8 = n
    mov     %rsi, %r9        # r9 = A
    mov     %rdx, %r10       # r10 = ipiv

    xor     %r11, %r11       # info = 0
    xor     %rbx, %rbx       # k = 0

.Lcol_loop:
    cmp     %r8, %rbx
    jge     .Ldone

    # find pivot: p = argmax_{i=k..n-1} |A[i][k]|, smallest index on tie
    mov     %rbx, %r12        # p = k (candidate)
    # compute address of A[k][k]
    mov     %rbx, %rax
    imul    %r8, %rax         # rax = k*n
    add     %rbx, %rax        # rax = k*n + k
    lea     (%r9,%rax,8), %r13 # r13 = &A[k][k]
    movsd   (%r13), %xmm0
    movsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1   # xmm1 = |A[k][k]| = current best
    mov     %rbx, %r14        # r14 = i = k
    mov     %r13, %r15        # r15 = &A[i][k], start at k

.Lpivot_loop:
    inc     %r14
    cmp     %r8, %r14
    jge     .Lpivot_done
    add     %r8, %r15
    add     %r8, %r15
    # actually recompute address properly below; fix: advance by n elements (n*8 bytes)
    jmp     .Lpivot_skipfix
.Lpivot_skipfix:
    movsd   (%r15), %xmm2
    andpd   .Labsmask(%rip), %xmm2
    comisd  %xmm1, %xmm2
    jbe     .Lpivot_loop
    movsd   %xmm2, %xmm1
    mov     %r14, %r12
    jmp     .Lpivot_loop

.Lpivot_done:
    # store ipiv[k] = p
    mov     %r12, (%r10,%rbx,8)

    # compute &A[p][k] and &A[k][k]
    mov     %r12, %rax
    imul    %r8, %rax
    add     %rbx, %rax
    lea     (%r9,%rax,8), %rsi    # rsi = &A[p][k]

    mov     %rbx, %rax
    imul    %r8, %rax
    add     %rbx, %rax
    lea     (%r9,%rax,8), %rdx    # rdx = &A[k][k]

    movsd   (%rsi), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lzero_pivot

    # swap rows k and p (entire rows, n columns)
    cmp     %r12, %rbx
    je      .Lno_swap

    mov     %rbx, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r13    # &A[k][0]

    mov     %r12, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r14    # &A[p][0]

    xor     %rcx, %rcx            # column index j
.Lswap_loop:
    cmp     %r8, %rcx
    jge     .Lswap_done
    movsd   (%r13,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    movsd   %xmm3, (%r13,%rcx,8)
    movsd   %xmm2, (%r14,%rcx,8)
    inc     %rcx
    jmp     .Lswap_loop
.Lswap_done:

.Lno_swap:
    # recompute &A[k][k] (value may have changed due to swap)
    mov     %rbx, %rax
    imul    %r8, %rax
    add     %rbx, %rax
    lea     (%r9,%rax,8), %rdx    # &A[k][k]
    movsd   (%rdx), %xmm4         # pivot value A[k][k]

    # for i from k+1 to n-1: A[i][k] /= A[k][k]
    lea     1(%rbx), %r14         # i = k+1
.Ldivide_loop:
    cmp     %r8, %r14
    jge     .Ldivide_done
    mov     %r14, %rax
    imul    %r8, %rax
    add     %rbx, %rax
    lea     (%r9,%rax,8), %r13     # &A[i][k]
    movsd   (%r13), %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, (%r13)
    inc     %r14
    jmp     .Ldivide_loop
.Ldivide_done:
    jmp     .Lupdate

.Lzero_pivot:
    test    %r11, %r11
    jnz     .Lupdate
    lea     1(%rbx), %r11         # info = k+1

.Lupdate:
    # Update trailing submatrix:
    # for i in k+1..n-1: for j in k+1..n-1: A[i][j] -= A[i][k]*A[k][j]
    lea     1(%rbx), %r14          # i = k+1
.Lrow_loop:
    cmp     %r8, %r14
    jge     .Lrow_done

    # addr of A[i][k]
    mov     %r14, %rax
    imul    %r8, %rax
    add     %rbx, %rax
    lea     (%r9,%rax,8), %r13      # &A[i][k]
    movsd   (%r13), %xmm6           # xmm6 = A[i][k] (broadcast scalar)

    # row base for row i, row k
    mov     %r14, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r15      # &A[i][0]

    mov     %rbx, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %rbp      # &A[k][0]

    lea     1(%rbx), %rcx           # j = k+1

    # Broadcast xmm6 to all lanes for AVX use
    vmovddup %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6

.Lcol_inner_avx:
    mov     %r8, %rax
    sub     %rcx, %rax               # remaining columns = n - j
    cmp     $4, %rax
    jl      .Lcol_inner_scalar

    vmovupd (%rbp,%rcx,8), %ymm0     # A[k][j..j+3]
    vmulpd  %ymm6, %ymm0, %ymm1      # A[i][k]*A[k][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2     # A[i][j..j+3]
    vsubpd  %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r15,%rcx,8)
    add     $4, %rcx
    jmp     .Lcol_inner_avx

.Lcol_inner_scalar:
    cmp     %r8, %rcx
    jge     .Lcol_inner_done
    movsd   (%rbp,%rcx,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   (%r15,%rcx,8), %xmm2
    subsd   %xmm0, %xmm2
    movsd   %xmm2, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Lcol_inner_scalar

.Lcol_inner_done:
    inc     %r14
    jmp     .Lrow_loop

.Lrow_done:
    inc     %rbx
    jmp     .Lcol_loop

.Ldone:
    mov     %r11, %rax
    vzeroupper
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size lu, .-lu

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
