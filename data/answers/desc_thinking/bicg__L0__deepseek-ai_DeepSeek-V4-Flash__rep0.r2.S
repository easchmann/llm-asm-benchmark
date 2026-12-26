    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   %rdi = m, %rsi = n
#   %rdx = A, %rcx = s, %r8 = q, %r9 = p
#   r is at 8(%rsp) on entry (after return address)

bicg:
    # Save callee-saved registers we'll use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    movq    %r9,  %r9           # p (already in r9, keep it)
    
    # r pointer is at 16(%rbp) because we pushed rbp, 5 callee-saved, and sub 8
    # Actually: original rsp+8 = return addr, so r is at 16(%rbp)
    movq    16(%rbp), %rax      # r pointer
    movq    %rax, %r10          # save r in r10 (caller-saved but we can use it)

    # Zero out s[0..m-1]
    xorps   %xmm0, %xmm0
    movq    $0, %rax            # j = 0
.Lzero_s:
    cmpq    %r12, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_s
.Lzero_done:

    # Outer loop over i = 0..n-1
    movq    $0, %r11            # i = 0
.Louter:
    cmpq    %r13, %r11
    jge     .Ldone

    # q[i] = 0.0
    xorps   %xmm1, %xmm1
    movsd   %xmm1, (%rbx,%r11,8)

    # Load r[i]
    movsd   (%r10,%r11,8), %xmm2    # r_i

    # Inner loop over j = 0..m-1
    movq    $0, %rcx            # j = 0 (rcx is caller-saved, fine)
.Linner:
    cmpq    %r12, %rcx
    jge     .Linner_done

    # Compute index = i*m + j
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rax       # &A[i*m+j]

    # Load A[i*m+j]
    movsd   (%rax), %xmm3          # A_ij

    # s[j] += r_i * A_ij
    mulsd   %xmm2, %xmm3           # r_i * A_ij
    movsd   (%r15,%rcx,8), %xmm4   # s[j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%rcx,8)

    # Load p[j]
    movsd   (%r9,%rcx,8), %xmm5    # p_j

    # q[i] += A_ij * p_j
    movsd   (%rax), %xmm6          # A_ij (reload)
    mulsd   %xmm5, %xmm6           # A_ij * p_j
    movsd   (%rbx,%r11,8), %xmm7   # q[i]
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rbx,%r11,8)

    incq    %rcx
    jmp     .Linner

.Linner_done:
    incq    %r11
    jmp     .Louter

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
