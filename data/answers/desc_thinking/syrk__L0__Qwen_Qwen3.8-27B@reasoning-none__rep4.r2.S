# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 ABI:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

.text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Make room for local variables: alpha, beta (each 8 bytes) = 16 bytes
    # Align stack to 16 bytes: currently rsp mod 16 = 0 after 5 pushes (each 8 bytes = 40 bytes)
    # After push: rsp = old_rsp - 40. old_rsp mod 16 = 0 (on entry per ABI), so rsp mod 16 = 8.
    # We need rsp mod 16 = 0 at any call (none here) but let's be safe.
    # Sub 16 for locals, then we have rsp mod 16 = 0 again.
    subq    $16, %rsp

    # Store alpha and beta in local memory
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # Check for n=0 or m=0 (though problem says at least 1, be safe)
    testq   %r12, %r12
    je      .Lend
    testq   %r13, %r13
    je      .Lend

    xorl    %eax, %eax          # i = 0
.Li_loop:
    # rax = i
    # Step 1: Scale C[i*n .. i*n+i] by beta
    # Compute base index: i * n
    movq    %r12, %rcx
    imulq   %rax, %rcx          # rcx = i * n
    leaq    (%r14, %rcx, 8), %rcx  # rcx = &C[i*n]

    leaq    (%rax, 1), %rdi     # rdi = i + 1 (number of elements to scale)
    movsd   8(%rsp), %xmm1      # xmm1 = beta

.Lscale_loop:
    movsd   (%rcx), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rdi
    jne     .Lscale_loop

    # Step 2: k loop over columns of A (k = 0 to m-1)
    xorl    %ecx, %ecx          # k = 0
.Lk_loop:
    # a_ik = A[i*m + k]
    movq    %r13, %rdi
    imulq   %rax, %rdi          # rdi = i * m
    addq    %rcx, %rdi          # rdi = i * m + k
    movsd   (%r15, %rdi, 8), %xmm2  # xmm2 = a_ik

    # c_base = &C[i*n]
    movq    %r12, %rdi
    imulq   %rax, %rdi          # rdi = i * n
    leaq    (%r14, %rdi, 8), %rdi  # rdi = &C[i*n]

    # j loop: update C[i*n + j] for j = 0..i
    xorl    %edx, %edx          # j = 0
    leaq    (%rax, 1), %r8      # r8 = i + 1 (number of j iterations)

.Lj_loop:
    # Pointer to C[i*n + j]
    leaq    (%rdi, %rdx, 8), %rsi
    movsd   (%rsi), %xmm4       # xmm4 = C[i*n+j]

    # A[j*m + k]
    movq    %r13, %r9
    imulq   %rdx, %r9
    addq    %rcx, %r9
    movsd   (%r15, %r9, 8), %xmm5  # xmm5 = A[j*m+k]

    # contribution = alpha * a_ik * A[j*m+k]
    # We need to preserve a_ik (xmm2) for next j iteration
    movapd  %xmm2, %xmm6        # xmm6 = a_ik (copy)
    mulsd   %xmm5, %xmm6        # xmm6 = a_ik * A[j*m+k]
    movsd   0(%rsp), %xmm3      # xmm3 = alpha
    mulsd   %xmm3, %xmm6        # xmm6 = alpha * a_ik * A[j*m+k]

    addsd   %xmm6, %xmm4        # xmm4 += contribution
    movsd   %xmm4, (%rsi)       # store back

    incq    %rdx
    cmpq    %r8, %rdx
    jl      .Lj_loop

.Lnext_k:
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lk_loop

    incq    %rax
    cmpq    %r12, %rax
    jl      .Li_loop

.Lend:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
