    .text
    .globl cholesky
cholesky:
    # Input: rdi = n, rsi = A (pointer)
    # Output: rax = return value (0 on success, j+1 on failure)

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp         # align stack

    mov     %rdi, %rbp       # n
    mov     %rsi, %rbx       # A
    xor     %r15, %r15       # j = 0
    
.Lj_loop:
    cmp     %rbp, %r15       # if (j >= n) break
    jge     .Ldone

    # Compute d = A[j*n + j]
    mov     %r15, %rax
    imul    %rbp, %rax
    lea     (%rbx,%rax,8), %r14   # r14 = &A[j*n]
    movsd   (%r14,%r15,8), %xmm0   # d = A[j,n]

    xor     %r13, %r13       # k = 0
    test    %r15, %r15
    jle     .Lskip_k1        # if j == 0, skip k loop

.Lk_loop1:
    movsd   (%r14,%r13,8), %xmm1
    movsd   (%r14,%r13,8), %xmm2
    mulsd   %xmm1, %xmm2
    subsd   %xmm2, %xmm0
    inc     %r13
    cmp     %r15, %r13
    jl      .Lk_loop1

.Lskip_k1:
    # Test d > 0.0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jbe     .Lfail           # if d <= 0, fail (not strictly > 0)

    # d = sqrt(d)
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r14,%r15,8)   # A[j,j] = d

    # Inner loop over i = j+1 .. n-1
    lea     1(%r15), %r12    # i = j+1
    cmp     %rbp, %r12
    jge     .Lnext_j

.Li_loop:
    # compute s = A[i*n + j]
    mov     %r12, %rax
    imul    %rbp, %rax
    lea     (%rbx,%rax,8), %rcx     # rcx = &A[i*n]
    movsd   (%rcx,%r15,8), %xmm1    # s = A[i,j]

    xor     %r13, %r13       # k = 0
    test    %r15, %r15
    jle     .Lskip_k2        # skip if j == 0

.Lk_loop2:
    movsd   (%rcx,%r13,8), %xmm2
    movsd   (%r14,%r13,8), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    inc     %r13
    cmp     %r15, %r13
    jl      .Lk_loop2

.Lskip_k2:
    divsd   %xmm0, %xmm1     # s / d
    movsd   %xmm1, (%rcx,%r15,8)   # A[i,j] = s/d

    inc     %r12
    cmp     %rbp, %r12
    jl      .Li_loop

.Lnext_j:
    inc     %r15
    jmp     .Lj_loop

.Lfail:
    lea     1(%r15), %rax    # return j+1
    jmp     .Lexit

.Ldone:
    xor     %eax, %eax       # return 0

.Lexit:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
