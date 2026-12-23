.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp               # align stack

    mov %rdi, %r10             # n
    mov %rsi, %r11             # x1
    mov %rdx, %r12             # x2
    mov %rcx, %r13             # y_1
    mov %r8, %r14              # y_2
    mov %r9, %r15              # A

    # Check if n == 0 (just in case), though per spec n >= 1
    test %r10, %r10
    jz .L_done

    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xor %rax, %rax             # i = 0
.L_loop1_i:
    xor %rbx, %rbx             # j = 0
    mov %r15, %rcx             # A_ptr = A
    imul %r10, %rax, %rdx      # i*n
    add %rdx, %rcx             # A + i*n

    # We'll accumulate into xmm0
    movsd (%r11,%rax,8), %xmm0 # x1[i]

.L_loop1_j:
    movsd (%rcx,%rbx,8), %xmm1    # A[i*n+j]
    movsd (%r13,%rbx,8), %xmm2    # y_1[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rbx
    cmp %r10, %rbx
    jl .L_loop1_j

    movsd %xmm0, (%r11,%rax,8)  # store x1[i]

    inc %rax
    cmp %r10, %rax
    jl .L_loop1_i

    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    xor %rax, %rax             # i = 0
.L_loop2_i:
    xor %rbx, %rbx             # j = 0

    # We'll accumulate into xmm0
    movsd (%r12,%rax,8), %xmm0 # x2[i]

.L_loop2_j:
    # address = A[j*n + i] = A + (j*n + i)*8
    mov %rbx, %rcx
    imul %r10, %rcx            # j*n
    add %rax, %rcx             # j*n + i
    movsd (%r15,%rcx,8), %xmm1 # A[j*n+i]
    movsd (%r14,%rbx,8), %xmm2 # y_2[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rbx
    cmp %r10, %rbx
    jl .L_loop2_j

    movsd %xmm0, (%r12,%rax,8)  # store x2[i]

    inc %rax
    cmp %r10, %rax
    jl .L_loop2_i

.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
