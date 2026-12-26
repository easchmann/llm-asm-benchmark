    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rsp) = r

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # Load r pointer from stack (offset from rbp)
    mov 16(%rbp), %r15        # r15 = r

    # Save original values that we'll need throughout
    mov %rdi, %r12            # r12 = m
    mov %rsi, %r13            # r13 = n
    mov %rdx, %r14            # r14 = A
    mov %rcx, %rbx            # rbx = s
    mov %r8, %r10             # r10 = q (need to save since r8 can be overwritten)
    mov %r9, %r11             # r11 = p

    # Zero out s[0..m-1]
    xor %eax, %eax            # i = 0
    xorps %xmm0, %xmm0        # zero for storing
.Lzero_s:
    cmp %r12, %rax
    jge .Lzero_done
    movsd %xmm0, (%rbx,%rax,8)  # s[i] = 0.0
    inc %rax
    jmp .Lzero_s
.Lzero_done:

    # Main loop over rows i = 0..n-1
    xor %rsi, %rsi            # i = 0 (row index)
.Lrow_loop:
    cmp %r13, %rsi
    jge .Ldone

    # Compute row start: A + i*m
    mov %r12, %rax            # rax = m
    imul %rsi, %rax           # rax = i*m
    lea (%r14,%rax,8), %rdi   # rdi = &A[i*m]  (row pointer)

    # Compute q[i] = sum_j A[i][j] * p[j]
    xorps %xmm0, %xmm0        # accumulator = 0
    xor %eax, %eax            # j = 0
.Lq_sum:
    cmp %r12, %rax
    jge .Lq_sum_done
    movsd (%rdi,%rax,8), %xmm1    # A[i*m+j]
    movsd (%r11,%rax,8), %xmm2    # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .Lq_sum
.Lq_sum_done:
    movsd %xmm0, (%r10,%rsi,8)    # q[i] = accumulator

    # Update s[j] += r[i] * A[i][j] for j=0..m-1
    movsd (%r15,%rsi,8), %xmm3    # r[i]
    xor %eax, %eax            # j = 0
.Ls_update:
    cmp %r12, %rax
    jge .Ls_update_done
    movsd (%rdi,%rax,8), %xmm4    # A[i*m+j]
    mulsd %xmm3, %xmm4            # r[i] * A[i*m+j]
    movsd (%rbx,%rax,8), %xmm5    # s[j]
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx,%rax,8)    # s[j] updated
    inc %rax
    jmp .Ls_update
.Ls_update_done:

    inc %rsi              # next row
    jmp .Lrow_loop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size bicg, .-bicg
