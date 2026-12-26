.text
.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    # Save callee-saved registers we use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack (after 6 pushes, need 8 to keep 16-byte alignment)

    # Copy n to a register we keep
    mov %rdi, %rbp        # rbp = n

    # Check if n == 0 (not required but safe)
    test %rbp, %rbp
    jz .Ldone

    # Initialize row index i = 0
    xor %r12d, %r12d      # r12 = i (row index)

.Lrow_loop:
    # For each row i, compute:
    # x1[i] += sum_j A[i*n+j] * y_1[j]
    # x2[i] += sum_j A[j*n+i] * y_2[j]   (column i of A)

    # Store pointers for this row
    # We'll use r13 = y_1 pointer, r14 = y_2 pointer, r15 = A row start
    mov %rcx, %r13        # r13 = y_1
    mov %r8, %r14         # r14 = y_2
    mov %r9, %r15         # r15 = A + i*n (will adjust)

    # Compute A + i*n: imul n, i -> rax = i*n
    mov %rbp, %rax
    imul %r12, %rax       # rax = i*n
    lea (%r9,%rax,8), %r15  # r15 = A + i*n*8 (double pointer)

    # Initialize accumulators for x1[i] and x2[i]
    # We'll use %xmm0 for x1 acc, %xmm1 for x2 acc
    xorpd %xmm0, %xmm0    # acc1 = 0.0
    xorpd %xmm1, %xmm1    # acc2 = 0.0

    # Column index j = 0
    xor %r13d, %r13d      # we'll reuse r13 as j counter (but keep original y_1 pointer in saved reg? 
                          # Actually we need original y_1 pointer, so use r14 for j counter? 
                          # Let's reorganize: use r10 for j, keep r13=y_1, r14=y_2
    # Reload r13 and r14 properly
    mov %rcx, %r13        # r13 = y_1
    mov %r8, %r14         # r14 = y_2
    xor %r10d, %r10d      # r10 = j

.Lcol_loop:
    # Load A[i*n + j] (from r15), y_1[j] (from r13), y_2[j] (from r14)
    movsd (%r15,%r10,8), %xmm2   # xmm2 = A[i*n+j]
    movsd (%r13,%r10,8), %xmm3   # xmm3 = y_1[j]
    movsd (%r14,%r10,8), %xmm4   # xmm4 = y_2[j]

    # acc1 += A[i*n+j] * y_1[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    # For acc2, we need A[j*n+i] = A[j*n + i]. We can compute that address as A + j*n + i.
    # But we have row pointer r15 = A + i*n. So A[j*n+i] = A + j*n + i = (A + i*n) + (j*n) + i - i*n? 
    # Better: compute directly: j*n + i. 
    # We'll find address: A + (j*n + i)*8. 
    # Compute j*n: imul r10, rbp -> r11 = j*n, then add i
    mov %rbp, %rax
    imul %r10, %rax       # rax = j*n
    add %r12, %rax        # rax = j*n + i
    movsd (%r9,%rax,8), %xmm5  # xmm5 = A[j*n+i]
    mulsd %xmm4, %xmm5    # * y_2[j]
    addsd %xmm5, %xmm1

    # increment j
    inc %r10
    cmp %rbp, %r10
    jl .Lcol_loop

    # After column loop: add acc to x1[i] and x2[i]
    movsd (%rsi,%r12,8), %xmm2   # load current x1[i]
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rsi,%r12,8)

    movsd (%rdx,%r12,8), %xmm2   # load current x2[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r12,8)

    # increment row index i
    inc %r12
    cmp %rbp, %r12
    jl .Lrow_loop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mvt, .-mvt
