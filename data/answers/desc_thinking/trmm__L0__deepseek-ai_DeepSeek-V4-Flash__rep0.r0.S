    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save arguments, compute constants
    mov    %rdi, %r15        # m
    mov    %rsi, %r14        # n
    mov    %rdx, %r13        # A
    mov    %rcx, %r12        # B
    movsd  %xmm0, -8(%rbp)   # store alpha

    # If m <= 0 or n <= 0, return
    test   %r15, %r15
    jle    .L_done
    test   %r14, %r14
    jle    .L_done

    # r10 = n (used for stride)
    mov    %r14, %r10

    # outer loop over i = 0 .. m-1
    xor    %r8, %r8          # i = 0
.L_i_loop:
    cmp    %r15, %r8
    jge    .L_done

    # inner loop over j = 0 .. n-1
    xor    %r9, %r9          # j = 0
.L_j_loop:
    cmp    %r14, %r9
    jge    .L_j_done

    # compute B[i*n + j] address: r11 = r12 + (i*n + j)*8
    mov    %r8, %rax
    imul   %r10, %rax
    add    %r9, %rax
    lea    (%r12,%rax,8), %r11   # r11 = &B[i*n + j]

    # load current B element
    movsd  (%r11), %xmm1

    # inner k loop: k = i+1 .. m-1
    lea    1(%r8), %rcx     # k = i+1
.L_k_loop:
    cmp    %r15, %rcx
    jge    .L_k_done

    # compute A[k*m + i] address: rsi = r13 + (k*m + i)*8
    mov    %rcx, %rax
    imul   %r15, %rax       # k*m
    add    %r8, %rax        # + i
    lea    (%r13,%rax,8), %rsi

    # load A[k*m + i]
    movsd  (%rsi), %xmm2

    # compute B[k*n + j] address: rdx = r12 + (k*n + j)*8
    mov    %rcx, %rax
    imul   %r10, %rax       # k*n
    add    %r9, %rax        # + j
    lea    (%r12,%rax,8), %rdx

    # load B[k*n + j]
    movsd  (%rdx), %xmm3

    # B[i*n+j] += A[k*m+i] * B[k*n+j]
    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r11)    # store back

    inc    %rcx
    jmp    .L_k_loop

.L_k_done:
    # B[i*n+j] = alpha * B[i*n+j]
    mulsd  -8(%rbp), %xmm1
    movsd  %xmm1, (%r11)

    inc    %r9
    jmp    .L_j_loop

.L_j_done:
    inc    %r8
    jmp    .L_i_loop

.L_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
