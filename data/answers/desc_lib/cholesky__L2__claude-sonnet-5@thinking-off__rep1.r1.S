/* call-id: 164154 */
.text
.globl cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# Algorithm: Cholesky-Banachiewicz decomposition
# Outer loop over i from 0 to n-1
# Inner loop over j from 0 to i
# sum = A[i*n+j] - dot(L[i][0..j-1], L[j][0..j-1])
# If j == i: diagonal element, must be positive, take sqrt
# Else: off-diagonal element, divide by L[j][j]
#
# Registers:
# r8  = n
# r9  = A
# r10 = i
# r11 = j
# r12 = k (inner loop)
# r13 = row i base offset (i*n), in elements
# r14 = row j base offset (j*n), in elements
# xmm0 = accumulator / sum

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # A

    xor     %r10, %r10         # i = 0
    xor     %r13, %r13         # row_i_base = 0

.Louter_i:
    cmp     %r8, %r10
    jge     .Ldone_ok

    xor     %r11, %r11         # j = 0
    xor     %r14, %r14         # row_j_base = 0

.Linner_j:
    cmp     %r10, %r11
    jg      .Lnext_i           # if j > i, done with this row

    # load A[i*n + j]
    mov     %r13, %rax
    add     %r11, %rax
    movsd   (%r9,%rax,8), %xmm0

    # subtract dot(L[i][0..j-1], L[j][0..j-1])
    xor     %r12, %r12         # k = 0

.Lkloop:
    cmp     %r11, %r12
    jge     .Lkloop_done

    # L[i][k] = A[i*n+k]
    mov     %r13, %rax
    add     %r12, %rax
    movsd   (%r9,%rax,8), %xmm1

    # L[j][k] = A[j*n+k]
    mov     %r14, %rax
    add     %r12, %rax
    movsd   (%r9,%rax,8), %xmm2

    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0

    inc     %r12
    jmp     .Lkloop

.Lkloop_done:
    # now xmm0 = sum
    cmp     %r11, %r10
    je      .Ldiag

    # off-diagonal: L[i][j] = sum / L[j][j]
    mov     %r14, %rax
    add     %r11, %rax         # j*n + j
    movsd   (%r9,%rax,8), %xmm1
    divsd   %xmm1, %xmm0

    mov     %r13, %rax
    add     %r11, %rax         # i*n + j
    movsd   %xmm0, (%r9,%rax,8)

    jmp     .Lnext_j

.Ldiag:
    # diagonal: check sum > 0
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0

    mov     %r13, %rax
    add     %r11, %rax         # i*n + i
    movsd   %xmm0, (%r9,%rax,8)

.Lnext_j:
    inc     %r11
    add     %r8, %r14          # row_j_base += n
    jmp     .Linner_j

.Lnext_i:
    inc     %r10
    add     %r8, %r13          # row_i_base += n
    jmp     .Louter_i

.Ldone_ok:
    xor     %rax, %rax
    jmp     .Lret

.Lfail:
    lea     1(%r10), %rax      # return i+1

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size cholesky, .-cholesky
