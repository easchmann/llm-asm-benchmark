    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = alpha (double), rcx = A, r8 = B

trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp

    # Save parameters and alpha
    mov     %rdi, %r15          # m
    mov     %rsi, %r14          # n
    movsd   %xmm0, %xmm6        # alpha in xmm6 for later
    mov     %rcx, %r12          # A
    mov     %r8, %r13           # B

    # We'll use:
    # r10 = loop index i (row)
    # r11 = loop index j (column)
    # rbx = pointer to A row (for column k)
    # rcx = pointer to B row
    # rdx = pointer to B column
    # rax = temporary

    # Loop over rows i = 0..m-1
    xor     %r10, %r10          # i = 0
.Lrow_loop:
    cmp     %r15, %r10
    jge     .Ldone

    # For each column j = 0..n-1
    xor     %r11, %r11          # j = 0
.Lcol_loop:
    cmp     %r14, %r11
    jge     .Lnext_row

    # Compute sum = 0
    xorps   %xmm0, %xmm0        # sum = 0.0

    # Loop over k = i+1 .. m-1
    lea     1(%r10), %rax       # k_start = i+1
    mov     %rax, %rcx          # k = i+1
.Lk_loop:
    cmp     %r15, %rcx
    jge     .Lsum_done

    # load A[k][i] = A[k*m + i]
    mov     %rcx, %rax          # k
    imul    %r15, %rax          # k*m
    add     %r10, %rax          # + i
    lea     (%r12,%rax,8), %rbx # pointer to A[k][i]
    movsd   (%rbx), %xmm1       # a_ki

    # load B[k][j] = B[k*n + j]
    mov     %rcx, %rax
    imul    %r14, %rax          # k*n
    add     %r11, %rax          # + j
    lea     (%r13,%rax,8), %rdx # pointer to B[k][j]
    movsd   (%rdx), %xmm2       # b_kj

    # sum += a_ki * b_kj
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    inc     %rcx                # k++
    jmp     .Lk_loop

.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    # compute B[i][j] index
    mov     %r10, %rax
    imul    %r14, %rax
    add     %r11, %rax
    lea     (%r13,%rax,8), %rdx # pointer to B[i][j]
    movsd   (%rdx), %xmm1       # original B[i][j]
    addsd   %xmm1, %xmm0        # B[i][j] + sum
    mulsd   %xmm6, %xmm0        # alpha * (B[i][j] + sum)
    movsd   %xmm0, (%rdx)       # store result

    inc     %r11                # j++
    jmp     .Lcol_loop

.Lnext_row:
    inc     %r10                # i++
    jmp     .Lrow_loop

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
