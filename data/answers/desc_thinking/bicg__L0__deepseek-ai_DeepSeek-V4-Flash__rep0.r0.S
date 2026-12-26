    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#   m = %rdi, n = %rsi
#   A = %rdx, s = %rcx, q = %r8, p = %r9, r = stack (%rbp+16)

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    movq    %r9,  %rbx          # p (we'll re-load below)
    movq    16(%rbp), %rbx      # r

    # Zero out s[0..m-1]
    xorps   %xmm0, %xmm0
    movq    %r12, %rcx          # m
    movq    %r15, %rdi          # s
    xorl    %eax, %eax
.Lzero_s:
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lzero_s

    # Outer loop over i = 0..n-1
    xorl    %r10d, %r10d        # i = 0
.Louter:
    cmpq    %r13, %r10          # if i >= n, done
    jge     .Ldone

    # q[i] = 0.0
    xorps   %xmm1, %xmm1
    movq    %rbx, %rdi          # q pointer
    movsd   %xmm1, (%rdi,%r10,8)

    # Load r[i]
    movq    %rbx, %rdi          # r pointer (we saved)
    movsd   (%rdi,%r10,8), %xmm2    # r_i

    # Inner loop over j = 0..m-1
    xorl    %r11d, %r11d        # j = 0
.Linner:
    cmpq    %r12, %r11
    jge     .Linner_done

    # index = i*m + j
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    leaq    (%r14,%rax,8), %rax       # &A[i*m+j]

    # load A[i*m+j] and p[j]
    movsd   (%rax), %xmm3          # A_ij
    movq    %r9, %rdi              # p pointer
    movsd   (%rdi,%r11,8), %xmm4   # p_j

    # s[j] += r_i * A_ij
    mulsd   %xmm2, %xmm3           # r_i * A_ij
    movq    %r15, %rdi             # s
    movsd   (%rdi,%r11,8), %xmm0   # s[j]
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi,%r11,8)

    # q[i] += A_ij * p_j
    movq    %r9, %rdi              # p
    movsd   (%rax), %xmm1          # A_ij again
    mulsd   %xmm4, %xmm1           # A_ij * p_j
    movq    %rbx, %rdi             # q
    movsd   (%rdi,%r10,8), %xmm5   # q[i]
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rdi,%r10,8)

    incq    %r11
    jmp     .Linner

.Linner_done:
    incq    %r10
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
