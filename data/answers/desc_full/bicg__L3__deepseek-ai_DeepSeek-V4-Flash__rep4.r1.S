    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#   A: n x m row-major, element (i,j) = A[i*m + j]
#   s, p: length m
#   q, r: length n
#   s = A^T * r   (s_i = sum_j A[j*m + i] * r[j])
#   q = A * p     (q_i = sum_j A[i*m + j] * p[j])

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q,
    # r9 = p, 16(%rbp) = r (after pushing rbp and setting frame)
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8, %rbx         # rbx = q
    movq    %r9, %r10         # r10 = p
    movq    16(%rbp), %r11    # r11 = r (7th arg)

    # ---- Compute s = A^T * r (size m) ----
    xorl    %eax, %eax        # i = 0
.Ls_loop:
    cmpq    %r12, %rax
    jge     .Lq_start

    xorpd   %xmm0, %xmm0      # sum = 0.0
    xorl    %ecx, %ecx        # j = 0
    # We need A[j*m + i] for j = 0..n-1
    # Start with pointer to A[i] (j=0, column i)
    movq    %r14, %rdx
    addq    %rax, %rdx        # rdx = A + i*8 (since rax is i, and elements are 8 bytes)
    jmp     .Ls_inner_check

.Ls_inner:
    movsd   (%rdx), %xmm1     # load A[j*m + i]
    mulsd   (%r11,%rcx,8), %xmm1  # * r[j]
    addsd   %xmm1, %xmm0
    # Advance to next row: A[j*m + i] -> A[(j+1)*m + i] 
    # Need to add m*8 bytes
    imulq   $8, %r12, %rdi    # rdi = m*8
    addq    %rdi, %rdx        # rdx += m*8
    incq    %rcx
.Ls_inner_check:
    cmpq    %r13, %rcx
    jl      .Ls_inner

.Ls_out:
    movsd   %xmm0, (%r15,%rax,8)   # s[i] = sum
    incq    %rax
    jmp     .Ls_loop

.Lq_start:
    # ---- Compute q = A * p (size n) ----
    xorl    %eax, %eax        # i = 0
.Lq_loop:
    cmpq    %r13, %rax
    jge     .Ldone

    xorpd   %xmm0, %xmm0      # sum = 0.0
    # pointer to row i: A + i*m*8
    movq    %r14, %rdx
    imulq   %r12, %rax, %rcx  # rcx = i*m
    shlq    $3, %rcx          # rcx = i*m*8
    addq    %rcx, %rdx        # rdx = A + i*m*8

    xorl    %ecx, %ecx        # j = 0
    jmp     .Lq_inner_check

.Lq_inner:
    movsd   (%rdx), %xmm1     # A[i*m + j]
    mulsd   (%r10,%rcx,8), %xmm1  # * p[j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    addq    $8, %rdx          # advance to next element (8 bytes)
.Lq_inner_check:
    cmpq    %r12, %rcx
    jl      .Lq_inner

.Lq_out:
    movsd   %xmm0, (%rbx,%rax,8)   # q[i] = sum
    incq    %rax
    jmp     .Lq_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
