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
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments in callee-saved registers
    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B
    movsd   %xmm0, %xmm8        # alpha (xmm8 is caller-saved but we won't call functions)

    # Use:
    #   r8  = i
    #   r9  = j
    #   r10 = k
    #   r11 = temp for addresses
    #   xmm0 = accumulator (sum)
    #   xmm1 = alpha
    #   xmm2 = B[i][j]
    #   xmm3 = temp

    # Outer loop over i (0 to m-1)
    xor     %r8d, %r8d          # i = 0
.Louter_i:
    cmp     %r12, %r8
    jge     .Ldone              # if i >= m, done

    # Inner loop over j (0 to n-1)
    xor     %r9d, %r9d          # j = 0
.Linner_j:
    cmp     %r13, %r9
    jge     .Lnext_i            # if j >= n, next i

    # Compute address of B[i][j]
    mov     %r8, %rax           # i
    imul    %r13, %rax          # i * n
    add     %r9, %rax           # i*n + j
    lea     (%r15,%rax,8), %r11 # &B[i][j]

    # Load B[i][j] into xmm2
    movsd   (%r11), %xmm2

    # Initialize sum to 0 in xmm0
    xorpd   %xmm0, %xmm0

    # Inner sum over k from i+1 to m-1
    mov     %r8, %r10
    inc     %r10                # k = i+1
.Linner_k:
    cmp     %r12, %r10
    jge     .Lsum_done          # if k >= m, done

    # Compute address of A[k][i] = A + (k*m + i)*8
    mov     %r10, %rax          # k
    imul    %r12, %rax          # k*m
    add     %r8, %rax           # k*m + i
    lea     (%r14,%rax,8), %rbx # &A[k][i]
    movsd   (%rbx), %xmm3       # load A[k][i]

    # Compute address of B[k][j] = B + (k*n + j)*8
    mov     %r10, %rax          # k
    imul    %r13, %rax          # k*n
    add     %r9, %rax           # k*n + j
    lea     (%r15,%rax,8), %rbx # &B[k][j]
    mulsd   (%rbx), %xmm3       # xmm3 = A[k][i] * B[k][j]
    addsd   %xmm3, %xmm0        # sum += A[k][i] * B[k][j]

    inc     %r10
    jmp     .Linner_k

.Lsum_done:
    # xmm2 = B[i][j] + sum
    addsd   %xmm0, %xmm2
    # xmm2 = alpha * (B[i][j] + sum)
    mulsd   %xmm8, %xmm2

    # Store result back to B[i][j]
    movsd   %xmm2, (%r11)

    inc     %r9
    jmp     .Linner_j

.Lnext_i:
    inc     %r8
    jmp     .Louter_i

.Ldone:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
