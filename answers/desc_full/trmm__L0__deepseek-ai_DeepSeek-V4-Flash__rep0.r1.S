    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha in a non-volatile register for the entire function
    movsd   %xmm0, -8(%rbp)

    # We'll use:
    # rbx = m
    # r12 = n
    # r13 = A
    # r14 = B
    # r15 = temporary for offset computations
    mov     %rdi, %rbx          # m
    mov     %rsi, %r12          # n
    mov     %rdx, %r13          # A
    mov     %rcx, %r14          # B

    # Main loop over i = 0 .. m-1
    xor     %r8, %r8            # i = 0
.Louter_i:
    cmp     %rbx, %r8
    jge     .Ldone

    # For each i, loop over j = 0 .. n-1
    xor     %r9, %r9            # j = 0
.Linner_j:
    cmp     %r12, %r9
    jge     .Lnext_i

    # Compute index for B[i*n + j]
    mov     %r8, %rax
    imul    %r12, %rax          # rax = i * n
    add     %r9, %rax           # rax = i*n + j
    lea     (%r14,%rax,8), %r10 # r10 = &B[i*n + j]

    # Load current B value
    movsd   (%r10), %xmm0

    # Inner loop over k = i+1 .. m-1
    lea     1(%r8), %r11        # k = i+1
.Linner_k:
    cmp     %rbx, %r11
    jge     .Lapply_alpha

    # Compute A[k*m + i] index: k*m + i
    mov     %r11, %rax
    imul    %rbx, %rax          # rax = k*m
    add     %r8, %rax           # rax = k*m + i
    movsd   (%r13,%rax,8), %xmm1   # load A[k*m + i]

    # Compute B[k*n + j] index: k*n + j
    mov     %r11, %rax
    imul    %r12, %rax          # rax = k*n
    add     %r9, %rax           # rax = k*n + j
    movsd   (%r14,%rax,8), %xmm2   # load B[k*n + j]

    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r11
    jmp     .Linner_k

.Lapply_alpha:
    # B[i*n + j] = alpha * B[i*n + j]
    movsd   -8(%rbp), %xmm1     # alpha
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)

    inc     %r9
    jmp     .Linner_j

.Lnext_i:
    inc     %r8
    jmp     .Louter_i

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size trmm, .-trmm
