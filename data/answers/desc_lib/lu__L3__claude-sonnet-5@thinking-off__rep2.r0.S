# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Computes LU factorization with partial pivoting, in place.
# Returns k+1 for first zero-pivot column k, else 0.

.globl lu
.text
.align 16
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi = n, rsi = A, rdx = ipiv
    mov  %rdi, %r8        # r8 = n
    mov  %rsi, %r9        # r9 = A
    mov  %rdx, %r10       # r10 = ipiv

    xor  %r11, %r11       # r11 = result (0 = success)
    xor  %r12, %r12       # r12 = k (column index)

.Lcol_loop:
    cmp  %r8, %r12
    jge  .Ldone

    # find pivot: among rows k..n-1, find row p with max abs(A[p*n+k])
    mov  %r12, %r13        # r13 = p (best row so far)
    # load A[k*n+k] into xmm0, take abs
    mov  %r12, %rax
    imul %r8, %rax
    add  %r12, %rax
    movsd (%r9,%rax,8), %xmm0
    movapd %xmm0, %xmm1
    # abs: clear sign bit
    pcmpeqb %xmm2, %xmm2
    psrlq $1, %xmm2        # xmm2 = mask with bit63=0, others 1
    andpd %xmm2, %xmm0     # xmm0 = |A[k,k]|  (best value so far)

    mov  %r12, %r14         # r14 = i (row iterator), start at k+1
    inc  %r14
.Lpivot_loop:
    cmp  %r8, %r14
    jge  .Lpivot_done
    mov  %r14, %rax
    imul %r8, %rax
    add  %r12, %rax
    movsd (%r9,%rax,8), %xmm1
    andpd %xmm2, %xmm1      # abs value
    ucomisd %xmm0, %xmm1
    jbe  .Lpivot_next       # if xmm1 <= xmm0, not strictly greater
    movapd %xmm1, %xmm0
    mov  %r14, %r13
.Lpivot_next:
    inc  %r14
    jmp  .Lpivot_loop
.Lpivot_done:

    # store ipiv[k] = p
    mov  %r13, (%r10,%r12,8)

    # check if pivot value (xmm0) is zero
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jne  .Lnonzero_pivot
    # zero pivot: record result if not already set
    test %r11, %r11
    jnz  .Lskip_result
    lea  1(%r12), %r11
.Lskip_result:
    jmp  .Lafter_elim        # skip swap and elimination for this column

.Lnonzero_pivot:
    # swap rows k and p (full length n), if p != k
    cmp  %r12, %r13
    je   .Lno_swap

    # row_k_ptr = A + k*n*8 ; row_p_ptr = A + p*n*8
    mov  %r12, %rbx
    imul %r8, %rbx
    lea  (%r9,%rbx,8), %rbx    # rbx = row k pointer
    mov  %r13, %rbp
    imul %r8, %rbp
    lea  (%r9,%rbp,8), %rbp    # rbp = row p pointer

    xor  %r15, %r15            # column iterator j
.Lswap_loop:
    cmp  %r8, %r15
    jge  .Lswap_done
    movsd (%rbx,%r15,8), %xmm4
    movsd (%rbp,%r15,8), %xmm5
    movsd %xmm5, (%rbx,%r15,8)
    movsd %xmm4, (%rbp,%r15,8)
    inc  %r15
    jmp  .Lswap_loop
.Lswap_done:
.Lno_swap:

    # Elimination: for rows i = k+1 .. n-1:
    #   factor = A[i*n+k] / A[k*n+k]
    #   A[i*n+k] = factor
    #   for j = k+1 .. n-1: A[i*n+j] -= factor * A[k*n+j]

    # pointer to row k
    mov  %r12, %rbx
    imul %r8, %rbx
    lea  (%r9,%rbx,8), %rbx     # rbx = row k pointer (base)

    # diagonal value A[k*n+k]
    movsd (%rbx,%r12,8), %xmm6  # xmm6 = pivot value

    mov  %r12, %r14
    inc  %r14                   # r14 = i, starting at k+1
.Lrow_loop:
    cmp  %r8, %r14
    jge  .Lafter_elim

    mov  %r14, %rbp
    imul %r8, %rbp
    lea  (%r9,%rbp,8), %rbp     # rbp = row i pointer

    movsd (%rbp,%r12,8), %xmm4  # A[i,k]
    divsd %xmm6, %xmm4          # factor = A[i,k]/A[k,k]
    movsd %xmm4, (%rbp,%r12,8)  # store factor

    # eliminate columns j = k+1 .. n-1
    mov  %r12, %r15
    inc  %r15
.Lelim_loop:
    cmp  %r8, %r15
    jge  .Lelim_done
    movsd (%rbx,%r15,8), %xmm5   # A[k,j]
    mulsd %xmm4, %xmm5           # factor * A[k,j]
    movsd (%rbp,%r15,8), %xmm7   # A[i,j]
    subsd %xmm5, %xmm7
    movsd %xmm7, (%rbp,%r15,8)
    inc  %r15
    jmp  .Lelim_loop
.Lelim_done:

    inc  %r14
    jmp  .Lrow_loop

.Lafter_elim:
    inc  %r12
    jmp  .Lcol_loop

.Ldone:
    mov  %r11, %rax

    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
