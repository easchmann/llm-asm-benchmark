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

    # Load r pointer from stack
    mov 16(%rbp), %r15        # r15 = r

    # Set all s[j] = 0 for j = 0..m-1
    mov %rdi, %rax            # rax = m
    test %rax, %rax
    jle .Ldone_s              # if m <= 0 skip

    xor %ecx, %ecx            # ecx = j = 0
.Lzero_s_loop:
    movl $0, (%rcx)           # s[j] = 0 (float zero, 4 bytes)
    # Actually we need 8-byte doubles; let's zero with xmm
    # Better: use xorpd + movsd
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rcx)       # s[j] = 0.0
    add $8, %rcx              # s += 8 bytes
    dec %rax
    jnz .Lzero_s_loop
.Ldone_s:

    # Now main computation
    # We will iterate over rows i = 0..n-1
    mov $0, %r12              # r12 = i (row index)
    mov %rsi, %rbx            # rbx = n

.Lrow_loop:
    test %rbx, %rbx
    jle .Lend                 # if n == 0 done  (but n>=1)
    
    # Compute pointer to row i: A + i*m
    mov %rdi, %rax            # rax = m
    imul %r12, %rax           # rax = i*m
    lea (%rdx,%rax,8), %r13   # r13 = &A[i*m]  (row start)

    # q[i] = sum_{j=0..m-1} A[i*m+j] * p[j]
    xor %r14, %r14            # r14 = j = 0
    xorps %xmm0, %xmm0        # accumulator = 0.0
    mov %rdi, %rax            # rax = m
.Lq_sum_loop:
    test %rax, %rax
    jle .Lq_sum_done
    
    # Load A[i*m+j]
    movsd (%r13,%r14,8), %xmm1
    # Load p[j]
    movsd (%r9,%r14,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r14
    dec %rax
    jmp .Lq_sum_loop
.Lq_sum_done:
    # Store q[i]
    movsd %xmm0, (%r8,%r12,8)

    # Now for each column j: s[j] += r[i] * A[i*m+j]
    # Load r[i]
    movsd (%r15,%r12,8), %xmm3   # xmm3 = r[i]
    # We iterate j=0..m-1
    xor %r14, %r14              # j = 0
    mov %rdi, %rax              # rax = m
.Ls_update_loop:
    test %rax, %rax
    jle .Ls_update_done

    # load A[i*m+j]
    movsd (%r13,%r14,8), %xmm4   # xmm4 = A
    mulsd %xmm3, %xmm4           # xmm4 = r[i]*A
    # load s[j]
    movsd (%rcx,%r14,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rcx,%r14,8)
    
    inc %r14
    dec %rax
    jmp .Ls_update_loop
.Ls_update_done:

    # Next row
    inc %r12
    dec %rbx
    jmp .Lrow_loop
.Lend:

    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size bicg, .-bicg
