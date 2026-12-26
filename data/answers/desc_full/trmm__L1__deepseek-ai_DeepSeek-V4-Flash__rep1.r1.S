    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B

trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save parameters
    mov     %rdi, %r15          # m
    mov     %rsi, %r14          # n
    movsd   %xmm0, %xmm6        # alpha
    mov     %rcx, %r12          # A
    mov     %r8, %r13           # B

    # Loop i = 0 .. m-1
    xor     %r10, %r10          # i = 0
.Lrow_loop:
    cmp     %r15, %r10
    jge     .Ldone

    # For each j
    xor     %r11, %r11          # j = 0
.Lcol_loop:
    cmp     %r14, %r11
    jge     .Lnext_row

    # sum = 0
    xorps   %xmm0, %xmm0

    # k = i+1 .. m-1
    lea     1(%r10), %rcx
.Lk_loop:
    cmp     %r15, %rcx
    jge     .Lsum_done

    # A[k][i]
    mov     %rcx, %rax
    imul    %r15, %rax
    add     %r10, %rax
    lea     (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm1

    # B[k][j]
    mov     %rcx, %rax
    imul    %r14, %rax
    add     %r11, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm2

    # sum += A[k][i] * B[k][j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    inc     %rcx
    jmp     .Lk_loop

.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    mov     %r10, %rax
    imul    %r14, %rax
    add     %r11, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%rdx)

    inc     %r11
    jmp     .Lcol_loop

.Lnext_row:
    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
