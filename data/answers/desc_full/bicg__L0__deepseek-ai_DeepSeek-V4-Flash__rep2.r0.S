    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack+8 = r

bicg:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp               # align stack

    # Save arguments in registers
    movq    %rdi, %r12             # m
    movq    %rsi, %r13             # n
    movq    %rdx, %r14             # A
    movq    %rcx, %r15             # s
    movq    %r8, %rbx              # q
    movq    %r9, %rcx              # p
    movq    16(%rbp), %rdx         # r (using new base pointer)

    # Initialize s[] to 0.0
    xorl    %eax, %eax
    movq    %r12, %rdi
    movq    %r15, %rsi
    call    memset_zero_double     # will jump to a local routine

    # Main loop over i = 0 to n-1
    xorl    %r8d, %r8d             # i = 0
.Lloop_i:
    cmpq    %r13, %r8             # i < n?
    jge     .Ldone

    # Initialize q[i] = 0.0
    movsd   (%rbx,%r8,8), %xmm0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%r8,8)

    # Inner loop over j = 0 to m-1
    xorl    %r9d, %r9d             # j = 0

    # Precompute r[i] once
    movsd   (%rdx,%r8,8), %xmm1    # r[i]

.Lloop_j:
    cmpq    %r12, %r9             # j < m?
    jge     .Lnext_i

    # Compute index A[i*m + j]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax), %rdi     # address of A[i*m + j]

    # Load A[i*m + j]
    movsd   (%rdi), %xmm2

    # s[j] = s[j] + r[i] * A[i*m + j]
    movsd   (%r15,%r9,8), %xmm3   # s[j]
    mulsd   %xmm1, %xmm2          # r[i] * A_val
    addsd   %xmm2, %xmm3          # s[j] + product
    movsd   %xmm3, (%r15,%r9,8)   # store back

    # Load A again for q computation
    movsd   (%rdi), %xmm2

    # q[i] = q[i] + A[i*m + j] * p[j]
    movsd   (%rcx,%r9,8), %xmm4   # p[j]
    mulsd   %xmm2, %xmm4          # A * p
    movsd   (%rbx,%r8,8), %xmm5   # q[i]
    addsd   %xmm4, %xmm5          # q[i] + product
    movsd   %xmm5, (%rbx,%r8,8)   # store back

    incq    %r9
    jmp     .Lloop_j

.Lnext_i:
    incq    %r8
    jmp     .Lloop_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Local helper: zero out m doubles starting at address
# Inputs: rdi = count, rsi = pointer
memset_zero_double:
    testq   %rdi, %rdi
    jle     .Lmemset_done
    je      .Lmemset_done
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
.Lmemset_loop:
    cmpq    %rax, %rdi
    jle     .Lmemset_done
    movsd   %xmm0, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lmemset_loop
.Lmemset_done:
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
