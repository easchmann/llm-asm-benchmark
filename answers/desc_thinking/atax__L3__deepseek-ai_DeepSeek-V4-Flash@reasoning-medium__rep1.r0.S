.text
.globl atax

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
atax:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx      # m
    mov %rsi, %rbp      # n
    mov %rdx, %r12      # A
    mov %rcx, %r13      # x
    mov %r8, %r14       # y
    mov %r9, %r15       # tmp

    # ---- Compute tmp = A * x ----
    xor %r8d, %r8d      # i = 0
.L1_outer:
    cmp %rbx, %r8
    jge .L1_done

    # rdx = &A[i][0]
    imul %rbp, %r8, %rax
    shl $3, %rax
    lea (%r12,%rax), %rdx

    xorpd %xmm2, %xmm2  # accumulator = 0

    # Vectorized dot product (2 doubles at a time)
    mov %rbp, %rax
    and $-2, %rax       # largest even <= n
    xor %ecx, %ecx      # j = 0
.L1_vec:
    cmp %rax, %rcx
    jge .L1_vec_end
    movupd (%r13,%rcx,8), %xmm0
    movupd (%rdx,%rcx,8), %xmm1
    mulpd %xmm0, %xmm1
    addpd %xmm1, %xmm2
    add $2, %rcx
    jmp .L1_vec
.L1_vec_end:

    # Horizontal sum of xmm2
    movapd %xmm2, %xmm0
    shufpd $0x01, %xmm2, %xmm2
    addpd %xmm2, %xmm0   # xmm0 = [sum, sum]

    # Handle tail if n is odd
    mov %rbp, %rax
    and $1, %rax
    jz .L1_tail_done
    mov %rbp, %rcx
    sub $1, %rcx
    movsd (%r13,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
.L1_tail_done:

    # tmp[i] = sum
    movsd %xmm0, (%r15,%r8,8)

    add $1, %r8
    jmp .L1_outer
.L1_done:

    # ---- Zero out the output vector y ----
    xorpd %xmm0, %xmm0
    mov %rbp, %rax
    and $-2, %rax
    xor %ecx, %ecx
.Lzero_vec:
    cmp %rax, %rcx
    jge .Lzero_vec_end
    movupd %xmm0, (%r14,%rcx,8)
    add $2, %rcx
    jmp .Lzero_vec
.Lzero_vec_end:
    mov %rbp, %rax
    and $1, %rax
    jz .Lzero_tail_done
    mov %rbp, %rcx
    sub $1, %rcx
    movsd %xmm0, (%r14,%rcx,8)
.Lzero_tail_done:

    # ---- Compute y = A^T * tmp ----
    xor %r8d, %r8d      # i = 0
.L2_outer:
    cmp %rbx, %r8
    jge .L2_done

    # t = tmp[i]
    movsd (%r15,%r8,8), %xmm0
    # Broadcast t to both lanes (xmm1 = [t, t])
    movapd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1

    # rdx = &A[i][0]
    imul %rbp, %r8, %rax
    shl $3, %rax
    lea (%r12,%rax), %rdx

    # Vectorized update of y (2 doubles at a time)
    mov %rbp, %rax
    and $-2, %rax
    xor %ecx, %ecx
.L2_vec:
    cmp %rax, %rcx
    jge .L2_vec_end
    movupd (%r14,%rcx,8), %xmm2
    movupd (%rdx,%rcx,8), %xmm3
    mulpd %xmm1, %xmm3
    addpd %xmm3, %xmm2
    movupd %xmm2, (%r14,%rcx,8)
    add $2, %rcx
    jmp .L2_vec
.L2_vec_end:

    # Tail element if n is odd
    mov %rbp, %rax
    and $1, %rax
    jz .L2_tail_done
    mov %rbp, %rcx
    sub $1, %rcx
    movsd (%r14,%rcx,8), %xmm2
    movsd (%rdx,%rcx,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r14,%rcx,8)
.L2_tail_done:

    add $1, %r8
    jmp .L2_outer
.L2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
