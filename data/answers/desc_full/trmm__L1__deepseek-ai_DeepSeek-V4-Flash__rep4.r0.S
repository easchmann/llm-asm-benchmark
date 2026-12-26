    .text
    .globl  trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save registers that hold arguments that we need later
    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # We'll use:
    #   r8  = i
    #   r9  = j
    #   r10 = k
    #   r11 = temporary (address calculation)
    #   xmm1 = alpha (copy)
    movsd   %xmm0, %xmm1        # keep alpha in xmm1

    # Outer loop over i (row of B) from 0 to m-1
    xor     %r8d, %r8d          # i = 0
.Louter_i:
    cmp     %r12, %r8           # i < m?
    jge     .Ldone

    # Inner loop over j (column of B) from 0 to n-1
    xor     %r9d, %r9d          # j = 0
.Linner_j:
    cmp     %r13, %r9           # j < n?
    jge     .Lnext_i

    # Compute address of B[i][j] = B + i*n + j
    imul    %r13, %r8, %r11     # r11 = i * n
    add     %r9, %r11           # r11 = i*n + j
    lea     (%r15,%r11,8), %r11 # r11 = &B[i][j]

    # Load B[i][j] into xmm2
    movsd   (%r11), %xmm2

    # Sum = 0 in xmm3
    xorpd   %xmm3, %xmm3

    # Inner sum over k from i+1 to m-1
    mov     %r8, %r10           # k = i
    inc     %r10                # k = i+1
.Linner_k:
    cmp     %r12, %r10          # k < m?
    jge     .Lsum_done

    # A[k][i] : index = k*m + i
    imul    %r12, %r10, %rax    # rax = k*m
    add     %r8, %rax           # rax = k*m + i
    lea     (%r14,%rax,8), %rax # rax = &A[k][i]
    movsd   (%rax), %xmm4       # xmm4 = A[k][i]

    # B[k][j] : index = k*n + j
    imul    %r13, %r10, %rbx    # rbx = k*n
    add     %r9, %rbx           # rbx = k*n + j
    lea     (%r15,%rbx,8), %rbx # rbx = &B[k][j]
    movsd   (%rbx), %xmm5       # xmm5 = B[k][j]

    # A[k][i] * B[k][j]
    mulsd   %xmm5, %xmm4        # xmm4 = A[k][i] * B[k][j]
    addsd   %xmm4, %xmm3        # sum += A[k][i] * B[k][j]

    inc     %r10                # k++
    jmp     .Linner_k

.Lsum_done:
    # B[i][j] + sum
    addsd   %xmm3, %xmm2        # xmm2 = B[i][j] + sum

    # alpha * (B[i][j] + sum)
    mulsd   %xmm1, %xmm2        # xmm2 = alpha * (...)

    # Store result
    movsd   %xmm2, (%r11)

    inc     %r9                 # j++
    jmp     .Linner_j

.Lnext_i:
    inc     %r8                 # i++
    jmp     .Louter_i

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
