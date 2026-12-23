    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx

    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # x
    mov     %r8, %rbx         # y
    # r9 = tmp

    # Part 1: Compute tmp = A * x
    xor     %r10, %r10        # i = 0
loop1_i:
    cmp     %r12, %r10
    jge     loop1_done

    xorpd   %xmm0, %xmm0      # accumulator = 0
    xor     %r11, %r11        # j = 0
    # Compute base address for row i: A + i*n
    imul    %r13, %r10, %rax
    lea     (%r14,%rax,8), %r8    # pointer to A[i][0]

loop1_j:
    cmp     %r13, %r11
    jge     loop1_j_done

    movsd   (%r8,%r11,8), %xmm1   # A[i][j]
    movsd   (%r15,%r11,8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r11
    jmp     loop1_j
loop1_j_done:
    movsd   %xmm0, (%r9,%r10,8)   # tmp[i] = sum
    inc     %r10
    jmp     loop1_i
loop1_done:

    # Part 2: Compute y = A^T * tmp
    # y[j] = sum_{i=0}^{m-1} A[i][j] * tmp[i]
    xor     %r10, %r10        # j = 0 (output index)
loop2_j:
    cmp     %r13, %r10
    jge     loop2_done

    xorpd   %xmm0, %xmm0      # accumulator = 0
    xor     %r11, %r11        # i = 0

loop2_i:
    cmp     %r12, %r11
    jge     loop2_i_done

    # A[i][j] = A + i*n + j
    imul    %r13, %r11, %rax
    add     %r10, %rax
    movsd   (%r14,%rax,8), %xmm1   # A[i][j]
    movsd   (%r9,%r11,8), %xmm2    # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r11
    jmp     loop2_i
loop2_i_done:
    movsd   %xmm0, (%rbx,%r10,8)   # y[j] = sum
    inc     %r10
    jmp     loop2_j
loop2_done:

    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size   atax, .-atax
