# long lu(long n, double *A, long *ipiv)
#
# Computes LU factorization with partial pivoting.
# PA = LU, ipiv records row interchanges for each step k.
# Returns k+1 for the first zero pivot encountered, or 0 if all pivots nonzero.
#
# Register usage (main loop over k):
#   rdi = n
#   rsi = A
#   rdx = ipiv
#   r8  = k
#   r9  = n (saved copy, since rdi may be reused)
#
# Algorithm per step k (0 <= k < n):
#   1. Find ipiv_k = row i in [k, n-1] maximizing |A[i*n+k]|.
#   2. ipiv[k] = ipiv_k
#   3. If ipiv_k != k, swap rows k and ipiv_k (full rows, all n columns).
#   4. If A[k*n+k] == 0, continue to next k (no elimination), and if this
#      is the first such zero pivot, remember the return value k+1.
#   5. Otherwise, for i in [k+1, n-1]:
#        factor = A[i*n+k] / A[k*n+k]
#        A[i*n+k] = factor
#        for j in [k+1, n-1]:
#            A[i*n+j] -= factor * A[k*n+j]

    .text
    .globl lu
    .type lu, @function

lu:
    # Save callee-saved registers we will use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Arguments: rdi=n, rsi=A, rdx=ipiv
    mov     %rdi, %r9        # r9 = n
    mov     %rsi, %r10       # r10 = A base
    mov     %rdx, %r11       # r11 = ipiv base

    xor     %r8, %r8         # r8 = k = 0
    xor     %rbp, %rbp       # rbp = return value accumulator (0 = no zero pivot yet)
    # We'll use rbp as: 0 means "not set yet", otherwise holds (first_zero_k + 1)

    test    %r9, %r9
    jle     .Ldone           # n <= 0 shouldn't happen but guard anyway

.Lk_loop:
    cmp     %r8, %r9
    jge     .Ldone           # k >= n -> done

    # ----- Step 1: find pivot row: max |A[i*n+k]| for i in [k, n-1] -----
    mov     %r8, %r12        # r12 = best_i = k
    # compute address of A[k*n+k]
    mov     %r8, %rax
    imul    %r9, %rax        # rax = k*n
    add     %r8, %rax        # rax = k*n + k
    lea     (%r10,%rax,8), %r13   # r13 = &A[k*n+k]
    movsd   (%r13), %xmm0
    andpd   .Labsmask(%rip), %xmm0   # xmm0 = best_val = |A[k*n+k]|

    mov     %r8, %r14        # r14 = i = k
    mov     %r13, %r15       # r15 = pointer to A[i*n+k], starts at A[k*n+k]

.Lpivot_search:
    inc     %r14
    cmp     %r14, %r9
    jle     .Lpivot_done
    add     %r9, %r15        # advance pointer by n elements (one row down, same column)
    lea     (%r15), %rax
    movsd   (%rax), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_search   # if xmm1 <= xmm0, not better
    movapd  %xmm1, %xmm0
    mov     %r14, %r12
    jmp     .Lpivot_search

.Lpivot_done:
    # r12 = ipiv_k (best row index)
    mov     %r12, (%r11,%r8,8)   # ipiv[k] = ipiv_k

    # ----- Step 3: swap rows k and ipiv_k if different -----
    cmp     %r8, %r12
    je      .Lno_swap

    # row k address: A + k*n*8
    mov     %r8, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %rcx   # rcx = &A[k*n]

    # row ipiv_k address: A + ipiv_k*n*8
    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %rdx   # rdx = &A[ipiv_k*n]

    # swap n doubles between rcx and rdx
    xor     %rax, %rax            # column counter j = 0
.Lswap_loop:
    cmp     %rax, %r9
    jle     .Lno_swap
    movsd   (%rcx,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lswap_loop

.Lno_swap:
    # ----- Step 4: check pivot value -----
    movsd   (%r13), %xmm0     # A[k*n+k], original pivot position (now possibly swapped)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Lpivot_nonzero
    # pivot is zero: record first zero pivot if not already recorded
    test    %rbp, %rbp
    jnz     .Lskip_elim       # already recorded a zero pivot earlier
    lea     1(%r8), %rbp      # rbp = k+1
.Lskip_elim:
    jmp     .Lnext_k

.Lpivot_nonzero:
    # ----- Step 5: elimination -----
    # pivot_val = A[k*n+k]
    movsd   (%r13), %xmm15    # xmm15 = pivot value, keep across inner loop (volatile but we reload each i anyway)

    # row k base pointer for columns k+1..n-1
    mov     %r8, %rax
    imul    %r9, %rax         # rax = k*n
    lea     (%r10,%rax,8), %r14   # r14 = &A[k*n]  (row k base)

    mov     %r8, %rbx
    inc     %rbx              # rbx = i, starting at k+1
.Lelim_row_loop:
    cmp     %rbx, %r9
    jge     .Lnext_k

    mov     %rbx, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %r15   # r15 = &A[i*n]  (row i base)

    movsd   (%r15,%r8,8), %xmm1    # xmm1 = A[i*n+k]
    movsd   (%r13), %xmm2          # xmm2 = pivot (A[k*n+k])
    divsd   %xmm2, %xmm1           # xmm1 = factor
    movsd   %xmm1, (%r15,%r8,8)    # store factor into A[i*n+k]

    # inner loop over j = k+1 .. n-1
    mov     %r8, %rcx
    inc     %rcx               # j = k+1
.Lelim_col_loop:
    cmp     %rcx, %r9
    jge     .Lelim_row_next

    movsd   (%r14,%rcx,8), %xmm3   # A[k*n+j]
    mulsd   %xmm1, %xmm3           # factor * A[k*n+j]
    movsd   (%r15,%rcx,8), %xmm4   # A[i*n+j]
    subsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%rcx,8)

    inc     %rcx
    jmp     .Lelim_col_loop

.Lelim_row_next:
    inc     %rbx
    jmp     .Lelim_row_loop

.Lnext_k:
    inc     %r8
    jmp     .Lk_loop

.Ldone:
    mov     %rbp, %rax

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
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
