/* long lu(long n, double *A, long *ipiv)
 * System V AMD64: rdi = n, rsi = A, rdx = ipiv, return value in rax.
 *
 * Register use:
 *   r8   = n
 *   r9   = A
 *   rdx  = ipiv (unchanged)
 *   rbp  = row stride in bytes (n*8)
 *   r11  = k (current column)
 *   r12  = return value (0 until the first zero pivot column, then k+1)
 *   r13  = p (pivot row)
 *   r14  = i (row index)
 *   r15  = j (column index)
 *   rbx  = pointer to row k
 *   rsi  = pointer to row i during elimination
 *   rcx  = pointer to A[i][k] during the pivot search, or to row p during the swap
 *   rax  = pointer to A[k][k]
 *   xmm7 = 0x7fff...ffff abs mask
 *   xmm2 = 0.0
 */

    .text
    .globl lu
    .type  lu, @function

lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov   %rdi, %r8                  # n
    mov   %rsi, %r9                  # A
    mov   %r8, %rbp
    shl   $3, %rbp                   # rbp = n*8 (row stride in bytes)
    xor   %r12, %r12                 # ret = 0

    pcmpeqd %xmm7, %xmm7
    psrlq $1, %xmm7                  # xmm7 = abs mask
    xorpd %xmm2, %xmm2               # xmm2 = 0.0

    xor   %r11, %r11                 # k = 0

kloop:
    cmp   %r8, %r11
    jge   kdone

    # rbx = &A[k][0]
    mov   %r11, %rbx
    imul  %rbp, %rbx
    add   %r9, %rbx

    # rax = &A[k][k]
    lea   (%rbx,%r11,8), %rax

    # xmm0 = |A[k][k]|, p = k
    movsd (%rax), %xmm0
    andpd %xmm7, %xmm0
    mov   %r11, %r13
    mov   %rax, %rcx                 # rcx = &A[k][k]
    lea   1(%r11), %r14              # i = k+1

ploop:
    cmp   %r8, %r14
    jge   pdone
    add   %rbp, %rcx                 # rcx = &A[i][k]
    movsd (%rcx), %xmm1
    andpd %xmm7, %xmm1
    ucomisd %xmm0, %xmm1             # compare xmm1 with xmm0
    jbe   pnext                      # skip if |a_i| <= best or unordered
    movapd %xmm1, %xmm0
    mov   %r14, %r13
pnext:
    inc   %r14
    jmp   ploop

pdone:
    mov   %r13, (%rdx,%r11,8)       # ipiv[k] = p

    # Zero pivot: p == k here, swap is a no-op, nothing is divided or eliminated.
    ucomisd %xmm2, %xmm0
    jp    nonzero                    # NaN is not zero
    jne   nonzero
    test  %r12, %r12
    jnz   zskip
    lea   1(%r11), %r12              # first zero column: ret = k+1
zskip:
    inc   %r11
    jmp   kloop

nonzero:
    # Swap rows k and p if p != k
    cmp   %r11, %r13
    je    noswap
    mov   %r13, %rcx
    imul  %rbp, %rcx
    add   %r9, %rcx                  # rcx = &A[p][0]
    xor   %r15, %r15
swl:
    cmp   %r8, %r15
    jge   noswap
    movsd (%rbx,%r15,8), %xmm3
    movsd (%rcx,%r15,8), %xmm4
    movsd %xmm4, (%rbx,%r15,8)
    movsd %xmm3, (%rcx,%r15,8)
    inc   %r15
    jmp   swl
noswap:

    # Pivot value A[k][k] (after swap) in xmm3
    movsd (%rbx,%r11,8), %xmm3

    # Elimination for rows i = k+1 .. n-1
    lea   1(%r11), %r14              # i = k+1
    mov   %rbx, %rsi
    add   %rbp, %rsi                 # rsi = &A[k+1][0]

ilo:
    cmp   %r8, %r14
    jge   eldone

    # l = A[i][k] / pivot, stored back in A[i][k]
    movsd (%rsi,%r11,8), %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, (%rsi,%r11,8)

    # A[i][j] -= l * A[k][j] for j = k+1 .. n-1
    lea   1(%r11), %r15
jlo:
    cmp   %r8, %r15
    jge   jdone
    movsd (%rbx,%r15,8), %xmm5       # A[k][j]
    mulsd %xmm4, %xmm5               # l * A[k][j]
    movsd (%rsi,%r15,8), %xmm6       # A[i][j]
    subsd %xmm5, %xmm6
    movsd %xmm6, (%rsi,%r15,8)
    inc   %r15
    jmp   jlo

jdone:
    add   %rbp, %rsi
    inc   %r14
    jmp   ilo

eldone:
    inc   %r11
    jmp   kloop

kdone:
    mov   %r12, %rax

    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
